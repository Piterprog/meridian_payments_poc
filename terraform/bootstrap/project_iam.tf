# Read-only access for the reviewers.
resource "google_project_iam_member" "reviewer_viewer" {
  project = var.project_id
  role    = "roles/viewer"
  member  = var.reviewer_principal
}
