"""Meridian PoC API: a single GET /health endpoint.

`db` and `secret` are real checks performed on every request:
- db:     SELECT 1 against Cloud SQL through a connection pool;
- secret: a read of the api-token secret from Secret Manager under the service's own identity.

Time budget per request (Cloud Run request timeout is 10 s):
  DB_WAIT_S 5 s (waiting for a pooled connection while the pool retries in the background)
  + DB_STATEMENT_TIMEOUT_MS 2 s + SECRET_TIMEOUT_S 2 s (retry included)  = 9 s worst case.
"""

import json
import os
import sys
import time

from flask import Flask, jsonify
from google.api_core.exceptions import ServiceUnavailable
from google.cloud import secretmanager
from psycopg_pool import ConnectionPool

CANDIDATE = os.environ.get("CANDIDATE", "")
COMMIT_SHA = os.environ.get("COMMIT_SHA", "unknown")
REGION = os.environ.get("REGION", "unknown")
PROJECT_ID = os.environ.get("PROJECT_ID", "")
API_TOKEN_SECRET = os.environ.get("API_TOKEN_SECRET", "api-token")

DB_WAIT_S = 5.0
DB_STATEMENT_TIMEOUT_MS = 2000
SECRET_TIMEOUT_S = 2.0  # whole secret step, the retry included
SECRET_RETRY_BACKOFF_S = 0.1
SECRET_MIN_RETRY_S = 0.3  # do not start a retry with less time than this left


def log(severity: str, message: str, **fields) -> None:
    """Structured log line for Cloud Logging. Never pass secret values here."""
    print(json.dumps({"severity": severity, "message": message, **fields}), file=sys.stderr, flush=True)


# The pool opens at import (one pool per gunicorn worker) and its background workers
# connect with exponential backoff. A cold start through Direct VPC egress can delay the
# first connection; the request below waits up to DB_WAIT_S for it instead of failing at once.
pool = ConnectionPool(
    kwargs={
        "host": os.environ.get("DB_HOST", "127.0.0.1"),
        "dbname": os.environ.get("DB_NAME", "meridian"),
        "user": os.environ.get("DB_USER", "app"),
        "password": os.environ.get("DB_PASSWORD", ""),
        "sslmode": os.environ.get("DB_SSLMODE", "require"),  # instance enforces ENCRYPTED_ONLY
        "connect_timeout": 3,
        "options": f"-c statement_timeout={DB_STATEMENT_TIMEOUT_MS}",
        "application_name": "meridian-api",
    },
    min_size=1,
    max_size=4,
    open=True,
    check=ConnectionPool.check_connection,  # drop dead connections, e.g. after the instance restarts
    timeout=DB_WAIT_S,
    name="meridian-db",
)

_secrets_client = None


def secrets_client() -> secretmanager.SecretManagerServiceClient:
    # Created lazily inside the worker process (gRPC clients must not cross a fork).
    global _secrets_client
    if _secrets_client is None:
        _secrets_client = secretmanager.SecretManagerServiceClient()
    return _secrets_client


def check_db() -> str:
    try:
        with pool.connection(timeout=DB_WAIT_S) as conn:
            row = conn.execute("SELECT 1", prepare=False).fetchone()
        return "ok" if row == (1,) else "error"
    except Exception as exc:  # noqa: BLE001 - any failure means "not ok"
        log("ERROR", "db check failed", error_type=type(exc).__name__, error=str(exc))
        return "error"


def check_secret() -> str:
    """Read the token within SECRET_TIMEOUT_S in total, retries included.

    With cpu_idle the instance gets no CPU between requests, and the idle gRPC channel to
    Secret Manager can be reset ("Stream removed", UNAVAILABLE). That one error is retried
    once, inside the same deadline. Real failures (NotFound, PermissionDenied, a disabled
    version, DeadlineExceeded) are not retried and report "error" at once.
    """
    name = f"projects/{PROJECT_ID}/secrets/{API_TOKEN_SECRET}/versions/latest"
    deadline = time.monotonic() + SECRET_TIMEOUT_S
    try:
        for attempt in (1, 2):
            remaining = deadline - time.monotonic()
            try:
                response = secrets_client().access_secret_version(
                    request={"name": name}, retry=None, timeout=remaining
                )
                return "ok" if response.payload.data else "error"
            except ServiceUnavailable as exc:
                if attempt == 2 or deadline - time.monotonic() < SECRET_MIN_RETRY_S:
                    raise
                log("WARNING", "secret read UNAVAILABLE, retrying once", error=str(exc))
                time.sleep(SECRET_RETRY_BACKOFF_S)
    except Exception as exc:  # noqa: BLE001
        log("ERROR", "secret check failed", error_type=type(exc).__name__, error=str(exc))
    return "error"


app = Flask(__name__)
app.json.sort_keys = False  # keep the field order of the health contract


@app.get("/health")
def health():
    db = check_db()
    secret = check_secret()
    body = {
        "candidate": CANDIDATE,
        "commit": COMMIT_SHA,
        "region": REGION,
        "db": db,
        "secret": secret,
    }
    status = 200 if db == "ok" and secret == "ok" else 503
    return jsonify(body), status


# Everything except GET /health is 404 (Cloud Run IAM cannot restrict a single path).
@app.errorhandler(404)
@app.errorhandler(405)
def not_found(_err):
    return jsonify({"error": "not found"}), 404
