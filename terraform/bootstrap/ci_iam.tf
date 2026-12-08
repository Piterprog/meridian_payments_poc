# Read-only identity for `terraform plan` of the poc stack on pull requests.
# It has no write roles: CI runs plan with -lock=false (ASSUMPTIONS A8),
# and the bootstrap stack is applied only from a laptop (A6).
resource "google_service_account" "ci_plan" {
  account_id   = "ci-terraform-plan"
  display_name = "CI: terraform plan (read-only)"

  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "ci_plan" {
  for_each = toset([
    "roles/viewer",
    "roles/iam.securityReviewer", # read IAM policies during refresh
  ])

  project = var.project_id
  role    = each.value
  member  = google_service_account.ci_plan.member
}

# State is read from the bucket only; no write, no lock.
resource "google_storage_bucket_iam_member" "ci_plan_state_read" {
  bucket = google_storage_bucket.tfstate.name
  role   = "roles/storage.objectViewer"
  member = google_service_account.ci_plan.member
}

# Only workflows from this repository may impersonate the plan SA.
resource "google_service_account_iam_member" "ci_plan_wif" {
  service_account_id = google_service_account.ci_plan.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository_id/${var.github_repository_id}"
}
