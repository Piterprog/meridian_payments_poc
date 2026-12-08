resource "random_id" "db_suffix" {
  byte_length = 3
}

resource "google_sql_database_instance" "main" {
  name             = "${local.prefix}-pg-${random_id.db_suffix.hex}"
  region           = var.region
  database_version = var.db_version

  # PoC only, so it can be torn down after the review (ASSUMPTIONS A2).
  deletion_protection = false

  settings {
    edition           = "ENTERPRISE" # PG16+ defaults to ENTERPRISE_PLUS, which rejects shared-core tiers
    tier              = var.db_tier
    availability_type = "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = 10
    disk_autoresize   = true

    disk_autoresize_limit = 20

    user_labels = var.labels

    ip_configuration {
      ipv4_enabled       = false # no public IP, not even behind the Auth Proxy
      private_network    = google_compute_network.vpc.id
      allocated_ip_range = google_compute_global_address.psa.name
      ssl_mode           = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled    = true
      start_time = "01:00"
      location   = var.region # residency: backups stay in the region (ASSUMPTIONS Q2)

      backup_retention_settings {
        retained_backups = 7
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day  = 7 # Sunday
      hour = 2
    }
  }

  depends_on = [google_service_networking_connection.psa]
}

resource "google_sql_database" "app" {
  name     = var.db_name
  instance = google_sql_database_instance.main.name
}

# The password comes from an ephemeral resource and is sent write-only:
# it never lands in state or plan files (ASSUMPTIONS A7).
resource "google_sql_user" "app" {
  name     = var.db_user
  instance = google_sql_database_instance.main.name

  password_wo         = ephemeral.random_password.db.result
  password_wo_version = var.db_password_version
}
