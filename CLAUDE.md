# CLAUDE.md

Interview exercise: Google Cloud Architect (Commit) — Meridian Payments PoC on GCP.

## Status

- Work started: 2026-12-08 13:53:18 IST (5-hour hard stop applies from this time).
- Stage 1: clarifications and assumptions — DONE (13:53:18 → 14:39:34 IST, 46 min).
- Stage 2: all infrastructure in Terraform (bootstrap + poc stacks) — DONE (14:46:36 → 15:34:42 IST, 48 min).
- Stage 3: application, Cloud Run, CI and documents (README, ASSUMPTIONS) — DONE (15:42:51 → 16:41:01 IST, 58 min). Total: 2 h 48 min; final redeploy by the user.

## Candidate

- Full name for the `candidate` field in `GET /health`: `Piter Kononihin`

## Language

- The user writes in Russian.
- Start every reply with a one-line English translation of the user's message, then answer in English only.
- All files, code and commit messages are in English.

## Rules

- Do not design or write code until `CLARIFICATIONS.md` is committed.
- Never modify `CLARIFICATIONS.md` after it is committed.
- Plan first and wait for the user's approval before writing code.
- Do not commit unless the user asks.

## Architecture decisions (mine — do not change without asking)

### Region

- europe-north1 (Finland) — EU (GDPR), Tier 1 Cloud Run pricing, cheapest Cloud SQL tier, closest cheap region to Lithuania; final region pending client answer

### Network

- Custom-mode VPC, NOT the default VPC; one subnet in europe-north1 (/24)
- Private Google Access and VPC flow logs enabled
- No ingress firewall rules from the internet (only IAP range 35.235.240.0/20 → 22 if a bastion is ever added)

### Database

- Cloud SQL for PostgreSQL, edition ENTERPRISE, tier db-f1-micro, ZONAL (no HA — PoC cost)
- Private IP only via Private Service Access; ipv4_enabled = false; ssl_mode = ENCRYPTED_ONLY
- Automated backups, 7-day retention; random suffix in instance name
- deletion_protection = false for the PoC only (documented)

### Compute

- Cloud Run v2 with Direct VPC egress (PRIVATE_RANGES_ONLY)
- min_instances = 0, small max_instances
- Dedicated service account; public invoker only because /health must be public
- DB connection with retry + startup probe (Direct VPC egress can delay connections on cold start)

### Secrets & IAM

- Secret Manager: db-password, api-token; app SA gets secretAccessor on these two secrets only
- api-token value is added out of band, never in Terraform or the repo
- Least privilege, no owner/editor for service accounts; separate SAs for app and CI
- <gcp-hr@comm-it.cloud> → roles/viewer on the project

### Terraform & CI

- Remote state in GCS (bootstrap stack: versioning, uniform access, public access prevention)
- CI: Workload Identity Federation with attribute_condition on this repo; plan on PR with a read-only SA
- Budget with alerts (50/90/100%) and labels on all resources (env, owner, app)

### Not built in the PoC (documented as production gaps)

- Cloud SQL HA, Load Balancer + Cloud Armor, Cloud NAT, bastion/IAP, VPN to AWS, CMEK

## AI corrections

### Stage 1

- Do not propose a region in the email; ask only about residency — I choose the region myself by price.
- Migrations: give our solution (CI-run Cloud Run Job + IAP break-glass), not only the risk.
- State an explicit API protection position (Load Balancer + Cloud Armor in production).
- Email wording: "organisations created since 2024", not "new organisations".
- "Stages" means our work stages, not the tasks in the PDF.
- ASSUMPTIONS: Q5 without "free trial"; A1 with the region price comparison; new A16 cost control; A10 with DB retry and startup probe.

### Stage 2

- Reviewer IAM member: `user:` → `group:` for gcp-hr@comm-it.cloud (API error 400); fixed with a `reviewer_principal` variable, no workaround.
- Wrong plan-file path given for the default VPC destroy; retried with the same approved plan file.

### Stage 3

- DB retry (~15 s) did not fit the 10 s request timeout; budget now 5 + 2 + 2 = 9 s.
- A10 had to be rewritten for the TCP startup probe, not extended with a new row.
- A PR from main would have carried 3 unpushed commits: push main first, PR with one commit only.
- Do not rewrite the default VPC history after the fact; A17 is enough.
- README teardown order was wrong (bucket emptied before bootstrap destroy); caught and fixed by me.
- Flask `jsonify` sorted the keys; fixed with `app.json.sort_keys = False` to keep the contract order.
