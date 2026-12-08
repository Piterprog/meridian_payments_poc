variable "project_id" {
  description = "GCP project that hosts the PoC."
  type        = string
}

variable "region" {
  description = "Region for every regional resource (see ASSUMPTIONS A1)."
  type        = string
  default     = "europe-north1"
}

variable "labels" {
  description = "Labels applied to every resource that supports them."
  type        = map(string)
}

variable "subnet_cidr" {
  description = "Primary range of the application subnet (Cloud Run Direct VPC egress uses it)."
  type        = string
  default     = "10.10.0.0/24"
}

variable "psa_prefix_length" {
  description = "Size of the range reserved for Private Service Access (Cloud SQL private IPs)."
  type        = number
  default     = 20
}

variable "db_version" {
  description = "Cloud SQL PostgreSQL major version."
  type        = string
  default     = "POSTGRES_17"
}

variable "db_tier" {
  description = "Cloud SQL machine tier. Shared-core tiers require edition ENTERPRISE."
  type        = string
  default     = "db-f1-micro"
}

variable "db_name" {
  description = "Application database name."
  type        = string
  default     = "meridian"
}

variable "db_user" {
  description = "Application database user."
  type        = string
  default     = "app"
}

variable "db_password_version" {
  description = "Bump to rotate the DB password: the SQL user and the db-password secret are updated together."
  type        = string
  default     = "1"
}
