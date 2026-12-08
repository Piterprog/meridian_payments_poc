#!/usr/bin/env bash
# Add a new version of the api-token secret out of band (never in Terraform or the repo).
# The value is read from stdin only: never pass it as an argument (shell history, ps).
#
#   ./scripts/set_api_token.sh               # prompts without echo
#   some-vault-cli get token | ./scripts/set_api_token.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-meridian-payments-517108}"
SECRET_ID="${SECRET_ID:-api-token}"

if [[ $# -gt 0 ]]; then
  echo "error: the token is read from stdin, not from arguments" >&2
  exit 1
fi

if [[ -t 0 ]]; then
  read -r -s -p "API token for ${SECRET_ID}: " TOKEN
  echo >&2
else
  IFS= read -r TOKEN || true
fi

if [[ -z "${TOKEN}" ]]; then
  echo "error: empty token" >&2
  exit 1
fi

printf '%s' "${TOKEN}" | gcloud secrets versions add "${SECRET_ID}" \
  --project "${PROJECT_ID}" --data-file=- --format="value(name)" \
  | sed 's|.*/versions/|added version |'
unset TOKEN
