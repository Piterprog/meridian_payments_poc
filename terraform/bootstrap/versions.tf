terraform {
  required_version = ">= 1.11"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
  }

  # The first apply ran with local state (the bucket did not exist yet);
  # the state was then moved here with `terraform init -migrate-state`.
  backend "gcs" {
    bucket = "meridian-payments-517108-tfstate"
    prefix = "bootstrap"
  }
}
