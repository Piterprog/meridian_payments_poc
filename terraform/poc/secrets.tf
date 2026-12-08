# One ephemeral password, used in the same run for the SQL user and the secret version,
# so both always match and neither stores it in state.
ephemeral "random_password" "db" {
  length  = 32
  special = false
}

# Replicas pinned to the region: automatic replication would store data outside the EU (ASSUMPTIONS Q2).
resource "google_secret_manager_secret" "db_password" {
  secret_id = "db-password"

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }
}

resource "google_secret_manager_secret_version" "db_password" {
  secret = google_secret_manager_secret.db_password.id

  secret_data_wo         = ephemeral.random_password.db.result
  secret_data_wo_version = var.db_password_version
}

# Container only: the value is added out of band by scripts/set_api_token.sh (ASSUMPTIONS A11).
resource "google_secret_manager_secret" "api_token" {
  secret_id = "api-token"

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }
}

# The app identity can read these two secrets and nothing else.
resource "google_secret_manager_secret_iam_member" "app" {
  for_each = {
    db_password = google_secret_manager_secret.db_password.id
    api_token   = google_secret_manager_secret.api_token.id
  }

  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.app.member
}
