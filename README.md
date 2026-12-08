# Meridian Payments — Google Cloud PoC

One API service on Cloud Run talking to Cloud SQL for PostgreSQL over a private network,
built entirely with Terraform. Live: `GET https://meridian-api-kacg7s5nqa-lz.a.run.app/health`.
Read first: [CLARIFICATIONS.md](CLARIFICATIONS.md) (the email to Meridian) and
[ASSUMPTIONS.md](ASSUMPTIONS.md) (every decision taken without an answer).

## Architecture

```text
Internet ──HTTPS──> Cloud Run "meridian-api" (europe-north1, SA meridian-api, min 0 / max 2)
                      │  Direct VPC egress, PRIVATE_RANGES_ONLY
                      ▼
            meridian-vpc (custom, 10.10.0.0/24, no firewall rules) ──PSA peering──> Cloud SQL
                                                    PostgreSQL 17, private IP only, TLS only
            Secret Manager (replicas in europe-north1): db-password, api-token
GitHub Actions ──OIDC / Workload Identity Federation──> ci-terraform-plan (read-only) ──> plan
```

Two Terraform stacks, state in GCS (`meridian-payments-517108-tfstate`):
`terraform/bootstrap` (APIs, state bucket, Artifact Registry, WIF, CI SA, budget, reviewer
access — applied from a laptop only) and `terraform/poc` (network, Cloud SQL, secrets, Cloud Run).

## Decisions and why

- **Cloud Run** over GKE/GCE: one stateless HTTP service, scale to zero for a 3-week PoC, no
  cluster or OS to patch, Direct VPC egress reaches the private database without a connector.
  GKE becomes worth it with many services or a platform team to run it.
- **Custom VPC, not the default VPC**: the default VPC has a subnet in every region and
  firewall rules allowing SSH/RDP from `0.0.0.0/0`; ours has one `/24` and zero firewall
  rules. Cloud SQL private IP does not need the app's VPC either: it peers in through
  Private Service Access.
- **Database never reachable from the internet**: `ipv4_enabled = false`, no Auth Proxy,
  no bastion; migrations from CI in the production target, not from laptops (O3).
- **No keys anywhere**: CI uses Workload Identity Federation bound to this repository's
  numeric ID; the plan SA is read-only and plans `poc` only with `-lock=false` (A6, A8).
- **Secrets**: read at runtime under the service's own identity; the DB password is
  write-only + ephemeral, so it is in neither state nor plan files (A7); `api-token` is added
  out of band with `scripts/set_api_token.sh` (A11).
- **`/health`**: `db` runs `SELECT 1` and `secret` reads Secret Manager on every request;
  200 when both pass, 503 otherwise; 9 s worst case inside a 10 s timeout (A10).
  `commit` is the SHA the deployed image was built from (A5), not necessarily `main`'s HEAD.
- **Region `europe-north1`** (cheapest EU tier, closest to Lithuania) and cost control:
  budget alerts, labels, scale to zero, `db-f1-micro` (A1, A16).

## How to run

```bash
cd terraform/bootstrap && cp terraform.tfvars.example terraform.tfvars   # fill in
terraform init && terraform apply           # first run only: comment out the gcs backend in
terraform init -migrate-state               # versions.tf (no bucket yet), then restore it and migrate
cd ../.. && ./scripts/build_and_push.sh      # prints image_tag=<short sha>
cd terraform/poc && cp terraform.tfvars.example terraform.tfvars   # set image_tag
terraform init && terraform apply
../../scripts/set_api_token.sh               # token from stdin
```

To ship a new version (after committing):

```bash
./scripts/build_and_push.sh                                        # prints image_tag=<sha>
cd terraform/poc && terraform apply -var image_tag=<sha>           # or update terraform.tfvars
gh variable set IMAGE_TAG -b <sha>                                 # keeps the CI plan free of drift
```

## Demonstrating the real checks

Each `/health` call runs the checks live; recorded on the deployed service (UTC):

| Step | `/health` result |
| --- | --- |
| Baseline | `db: ok, secret: ok` → **200** in 0.34 s |
| `gcloud sql instances patch --activation-policy=NEVER` (53 s) | `db: error, secret: ok` → **503** in 5.3 s (5 s pool wait) |
| `--activation-policy=ALWAYS` (operation 11.5 min) | `terraform plan` → No changes; `db: ok, secret: ok` → **200** in 0.29 s, <1 min after the operation finished, same container instance (the pool reconnected by itself, no restart) |
| `gcloud secrets versions disable 1 --secret=api-token` | `db: ok, secret: error` → **503** in 0.39 s |
| `gcloud secrets versions enable 1 --secret=api-token` | `db: ok, secret: ok` → **200** in 0.28 s |

A first secret run overlapped the database start: the status stayed 503 because of `db`,
while `secret` still switched `ok → error → ok` independently. Note: the instance showed
`RUNNABLE` before PostgreSQL accepted connections — wait for the start *operation* to finish.

`activation_policy` is not in the Terraform code, so stopping the database is not seen as
drift (`terraform plan` → No changes). Production: set `activation_policy = "ALWAYS"`
explicitly and add an uptime check with alerting on `/health`.

## CI (bonus)

`.github/workflows/terraform-plan.yml` runs `terraform plan` of `terraform/poc` on pull
requests. It authenticates through Workload Identity Federation as the read-only
`ci-terraform-plan`: no keys and no GitHub secrets (inputs are repository variables).
Tested on [PR #1](https://github.com/Piterprog/meridian_payments_poc/pull/1), which
triggered on its own file: green, `No changes`.

## Cost

About $10–11/month, mostly Cloud SQL `db-f1-micro`; Cloud Run scales to zero. Budget of
75 ILS with alerts at 50/90/100%.

## Findings during the build

Enabling the Compute API auto-created the default VPC with SSH/RDP open; removed through
Terraform import + destroy (A17). The reviewers' address is a Google group (`group:`, not
`user:`). With `cpu_idle` the idle gRPC channel to Secret Manager can be reset; a narrow
retry on `UNAVAILABLE` within the 2 s budget handles it (A10).

## Production gaps (not built, by decision)

Cloud SQL HA and PITR · Load Balancer + Cloud Armor, ingress via LB only · Cloud NAT
(if the provider allowlists IPs) · migration Cloud Run Job + IAP break-glass bastion ·
CMEK, VPC Service Controls · regional log buckets · apply from CI with approvals ·
`sslmode=verify-ca` · IAM database auth instead of a password · uptime checks and alerts.

## Teardown

```bash
cd terraform/poc && terraform destroy
cd ../bootstrap      # the state bucket holds bootstrap's own state and has force_destroy = false:
# 1. comment out the backend "gcs" block, then copy the state back to local:
terraform init -migrate-state
# 2. empty the bucket, all object versions included:
gcloud storage rm -r --all-versions "gs://meridian-payments-517108-tfstate/**"
terraform destroy
```

## Time spent

About **2 h 48 min** of the 5-hour budget (13:53 → 16:41 IST, 8 Dec 2026), plus the final
redeploy. Stage 1, clarification email and assumptions: 46 min. Stage 2, all Terraform
(bootstrap + poc): 48 min. Stage 3, app, Cloud Run, CI, demo and docs: 58 min (of which about
12 min waiting for Cloud SQL to restart in the demo). The rest: reviews between stages.

## With more time

Apply-on-merge with a GitHub Environment and a separate apply SA; the migration job;
server-certificate verification; an uptime check and alert policy in Terraform; modules
for network/database/service ahead of a separate US stack.

## Working with AI

I worked with Claude Code (Opus 5.5) in one session. Claude suggested,
I decided. I approved every apply. Nothing changed in GCP without my OK.
The full session log is in `AI_logs/`.

**My decisions:**

- region europe-north1: I compared EU regions by price;
- own VPC, not the default one;
- no public IP on the database;
- CI without keys (WIF), CI only runs plan, apply from my laptop;
- budget with alerts from the start;
- show that /health checks are real: stop the database, disable the secret.

**Where I corrected Claude** (full list in CLAUDE.md):

- it suggested regions for the client email; I told it to ask only about residency;
- for migrations it showed the risk but no solution; I added one;
- it missed `deletion_policy = "ABANDON"` and the EU backup location;
- DB retry was 15 s, but the request timeout is 10 s;
- the CI pull request would have carried 3 extra commits; I pushed main first.

**What Claude found:**

- the default VPC with SSH/RDP open, created by the Compute API;
- the Secret Manager connection breaks after idle time;
- Flask changed the order of the /health fields;
- a mistake in its own teardown steps.

**How I checked:**

- read every plan before apply;
- checked the DB password is not in state or plan files;
- tested the app locally with Postgres;
- stopped the database and disabled the secret on the live service;
- ran CI on a real pull request.

**Next time:** plan mode from the first prompt. At the start I worked in auto mode; I switched
to manual mode, so every step waited for my OK.
