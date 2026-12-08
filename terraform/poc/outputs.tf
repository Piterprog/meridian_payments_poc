output "network_id" {
  value = google_compute_network.vpc.id
}

output "subnet_id" {
  value = google_compute_subnetwork.app.id
}

output "db_instance_name" {
  value = google_sql_database_instance.main.name
}

output "db_connection_name" {
  value = google_sql_database_instance.main.connection_name
}

output "db_private_ip" {
  value = google_sql_database_instance.main.private_ip_address
}

output "db_name" {
  value = google_sql_database.app.name
}

output "db_user" {
  value = google_sql_user.app.name
}

output "secret_ids" {
  value = {
    db_password = google_secret_manager_secret.db_password.secret_id
    api_token   = google_secret_manager_secret.api_token.secret_id
  }
}

output "service_url" {
  value = google_cloud_run_v2_service.api.uri
}

output "health_url" {
  value = "${google_cloud_run_v2_service.api.uri}/health"
}

output "app_service_account" {
  value = google_service_account.app.email
}
