# Custom-mode VPC: one subnet in one region, nothing else (ASSUMPTIONS O1).
resource "google_compute_network" "vpc" {
  name                    = "${local.prefix}-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
}

resource "google_compute_subnetwork" "app" {
  name                     = "${local.prefix}-${var.region}"
  region                   = var.region
  network                  = google_compute_network.vpc.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# No google_compute_firewall resources on purpose: the implicit deny-all ingress rule applies.
# If a bastion is ever added, allow only 35.235.240.0/20 (IAP) on tcp:22 to its tag.

# Private Service Access: Cloud SQL lives in a Google-managed VPC peered to ours.
resource "google_compute_global_address" "psa" {
  name          = "${local.prefix}-psa"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = var.psa_prefix_length
  network       = google_compute_network.vpc.id
}

resource "google_service_networking_connection" "psa" {
  network                 = google_compute_network.vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.psa.name]

  # Deleting the peering fails while Cloud SQL still holds the producer side;
  # abandon it on destroy and let the VPC deletion clean it up.
  deletion_policy = "ABANDON"
}
