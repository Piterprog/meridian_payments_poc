variable "project_id" {
  description = "GCP project that hosts the PoC."
  type        = string
}

variable "region" {
  description = "Region for every regional resource (see ASSUMPTIONS A1)."
  type        = string
  default     = "europe-north1"
}

variable "billing_account_id" {
  description = "Billing account the budget is attached to, e.g. 000000-000000-000000."
  type        = string
}

variable "budget_amount" {
  description = "Monthly budget in whole units of budget_currency."
  type        = number
}

variable "budget_currency" {
  description = "ISO 4217 code; must match the billing account currency."
  type        = string
}

variable "github_repository" {
  description = "owner/name of the GitHub repository allowed to use WIF (informational, used in the provider description)."
  type        = string
}

variable "github_repository_id" {
  description = "Numeric GitHub repository ID. Used instead of the name so a re-created repo with the same name gets no access."
  type        = string
}

variable "github_owner_id" {
  description = "Numeric GitHub owner (user/org) ID."
  type        = string
}

variable "reviewer_principal" {
  description = "IAM principal with type prefix (user:, group:) that gets read-only access for the review."
  type        = string

  validation {
    condition     = can(regex("^(user|group):", var.reviewer_principal))
    error_message = "Use an IAM principal with its type, e.g. group:team@example.com."
  }
}

variable "labels" {
  description = "Labels applied to every resource that supports them."
  type        = map(string)
}
