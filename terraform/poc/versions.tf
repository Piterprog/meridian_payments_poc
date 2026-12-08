terraform {
  required_version = ">= 1.11" # write-only arguments

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9" # ephemeral random_password
    }
  }

  backend "gcs" {
    bucket = "meridian-payments-517108-tfstate"
    prefix = "poc"
  }
}
