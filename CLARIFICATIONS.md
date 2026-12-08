**To:** Platform Lead, Meridian Payments
**From:** Piter Kononihin, Google Cloud Architect, Commit
**Subject:** Google Cloud PoC: three changes to the brief and five questions before we build

Hi,

Thank you for the brief. It is clear on what matters most: one API service, Postgres, no database exposure to the internet, and no secrets in code. Before we start building, there are three places where I would recommend a different approach, and five questions where the answer changes what we build. None of this extends the agreed scope. The changes keep the same deliverable and make it closer to what your auditors will expect in production.

**Three changes I recommend**

**1. A dedicated VPC instead of the default VPC.** Cloud SQL private IP does not need the database in the application's VPC. Cloud SQL runs in a Google-managed network and connects to ours through private service access. The default VPC also brings things your auditors will flag: a subnet in every region worldwide, including the US, and firewall rules that allow SSH and RDP from any internet address. Its fixed address range may also overlap with your AWS networks if we connect the two clouds during the migration. A custom VPC with one subnet in one EU region is the same amount of work for us, and it is what production would look like.

**2. No JSON key for GitHub Actions.** A service account key does not expire. Anyone who can edit a workflow can read it, and with `terraform apply` rights it is effectively owner access to the project. Google blocks key creation by default in organisations created since 2024 for this reason. I recommend Workload Identity Federation instead: GitHub Actions gets short-lived credentials for a specific repository and branch, and no secret is stored anywhere. The workflow looks almost the same. I would also have the pipeline run `terraform plan` on pull requests, and `apply` only after a reviewed merge.

**3. Schema migrations from the pipeline, not from laptops.** Developer laptops reaching the production database cannot be squared with "not reachable from the internet under any circumstances". It is also a segregation-of-duties finding in a payments audit. My proposal:

- Migrations run as a Cloud Run Job inside the VPC, triggered by CI, so every schema change is reviewed and logged.
- For incidents there is a break-glass path: an IAP tunnel to a bastion with no external IP. Access is granted per person, for a limited time, and audited.
- The database gets no public IP at all, not even behind the Cloud SQL Auth Proxy.

Developers keep a local Postgres for day-to-day work. If you need laptop access to a shared dev database, tell me and we can scope that separately.

For the API itself, my position is that in production it sits behind an external HTTPS Load Balancer with Cloud Armor, and the service accepts traffic only from the load balancer. In this PoC only `/health` is public. The load balancer and WAF are not built until you confirm the questions below.

**Five questions that change the design**

1. **Regulatory scope.** Does this service, or its database, ever handle card data (PCI DSS scope)? Are you supervised by the Bank of Lithuania as a payment or e-money institution, so that DORA and the EBA outsourcing guidelines apply to this move? This decides how far we go on encryption keys, logging and access controls.
2. **Data residency.** Must customer data, backups and logs stay in the EU? When you serve US customers, do they need a separate data domain, or may their data sit in the same EU database? I will pick the EU region myself; what I need from you is the residency rule.
3. **Who calls the API?** Merchants over the internet, your own apps, or only internal systems? This decides the WAF rules, whether we need mutual TLS, and whether there should be a public endpoint at all.
4. **Does the third-party provider allowlist caller IP addresses?** If it does, we need a fixed outbound IP (Cloud NAT), and you will need to register it with the provider.
5. **Your Google Cloud organisation and identity.** Is there an organisation and billing account we should deploy into, or do we use a standalone project for the evaluation? Where was your platform team's service account created, and with which roles? How do your people sign in: Google Workspace or Cloud Identity, or federation from your existing identity provider (Entra ID, Okta)?

**Until we hear back**

I will build the cheapest option that is still secure, and keep every step reversible:

- one project and one EU region
- a custom VPC, and Cloud SQL with a private IP only
- secrets in Secret Manager, read by the service under its own identity
- Workload Identity Federation for CI
- synthetic data only
- a budget with alerts from day one

I will not build high availability, the load balancer and Cloud Armor, or Cloud NAT until you decide on them, because each one adds cost and depends on your answers above.

A 20-minute call is probably the fastest way through this if that suits you better.

Best regards,
Piter Kononihin
Google Cloud Architect, Commit
