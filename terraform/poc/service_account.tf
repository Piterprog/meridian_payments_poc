# Runtime identity of the API. No project-level roles: it only reads its two secrets
# (secrets.tf). It needs no roles/cloudsql.client because it connects to the private IP
# directly with a password, not through the Cloud SQL connector or Auth Proxy.
resource "google_service_account" "app" {
  account_id   = "meridian-api"
  display_name = "Meridian API (Cloud Run runtime)"
}
