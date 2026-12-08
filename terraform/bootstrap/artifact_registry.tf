# Lives in bootstrap so the image exists before the poc stack creates Cloud Run.
resource "google_artifact_registry_repository" "images" {
  repository_id = "meridian"
  location      = var.region
  format        = "DOCKER"
  description   = "Container images for the Meridian PoC"

  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = 5
    }
  }

  cleanup_policies {
    id     = "delete-older-than-30d"
    action = "DELETE"
    condition {
      tag_state  = "ANY"
      older_than = "2592000s"
    }
  }

  depends_on = [google_project_service.this]
}
