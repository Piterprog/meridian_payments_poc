locals {
  image = "${var.region}-docker.pkg.dev/${var.project_id}/meridian/meridian-api:${var.image_tag}"
}

resource "google_cloud_run_v2_service" "api" {
  name     = "${local.prefix}-api"
  location = var.region

  # Public because /health must be public. Production: INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER
  # behind an external HTTPS Load Balancer with Cloud Armor (ASSUMPTIONS O4).
  ingress = "INGRESS_TRAFFIC_ALL"

  # The v2 resource defaults to true; the PoC must be easy to tear down after the review.
  deletion_protection = false

  template {
    service_account                  = google_service_account.app.email
    timeout                          = "10s" # see the time budget in app/main.py
    max_instance_request_concurrency = 20

    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }

    # Direct VPC egress: only private ranges (Cloud SQL private IP) go through the VPC.
    vpc_access {
      egress = "PRIVATE_RANGES_ONLY"
      network_interfaces {
        network    = google_compute_network.vpc.id
        subnetwork = google_compute_subnetwork.app.id
      }
    }

    containers {
      image = local.image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle          = true # CPU billed only while serving requests
        startup_cpu_boost = true
      }

      env {
        name  = "CANDIDATE"
        value = var.candidate_name
      }
      env {
        name  = "COMMIT_SHA"
        value = var.image_tag
      }
      env {
        name  = "REGION"
        value = var.region
      }
      env {
        name  = "PROJECT_ID"
        value = var.project_id
      }
      env {
        name  = "DB_HOST"
        value = google_sql_database_instance.main.private_ip_address
      }
      env {
        name  = "DB_NAME"
        value = google_sql_database.app.name
      }
      env {
        name  = "DB_USER"
        value = google_sql_user.app.name
      }
      env {
        name  = "API_TOKEN_SECRET"
        value = google_secret_manager_secret.api_token.secret_id
      }

      # Resolved by Cloud Run under the service's identity. Pinned to the version Terraform
      # created, so rotating the password (db_password_version) rolls a new revision.
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.db_password.secret_id
            version = google_secret_manager_secret_version.db_password.version
          }
        }
      }

      # TCP, not HTTP on /health: a missing token or a stopped DB must show in /health,
      # not block the rollout (ASSUMPTIONS A10).
      startup_probe {
        initial_delay_seconds = 0
        period_seconds        = 3
        timeout_seconds       = 2
        failure_threshold     = 10
        tcp_socket {
          port = 8080
        }
      }
    }
  }

  depends_on = [google_secret_manager_secret_iam_member.app]
}

# Anyone may call the service: it only answers GET /health (ASSUMPTIONS A12).
resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.api.name
  location = google_cloud_run_v2_service.api.location
  role     = "roles/run.invoker"
  member   = "allUsers"
}
