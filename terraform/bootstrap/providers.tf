provider "google" {
  project = var.project_id
  region  = var.region

  # The Billing Budgets API rejects user credentials without a quota project.
  billing_project       = var.project_id
  user_project_override = true

  default_labels = var.labels
}

data "google_project" "this" {
  project_id = var.project_id
}
