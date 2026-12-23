variable "bucket_names" {
  description = "Archive buckets to manage. The access roles cover only names that start with 'cold-archive-'."
  type        = set(string)

  validation {
    condition     = length(var.bucket_names) > 0 && alltrue([for name in var.bucket_names : can(regex("^cold-archive-[a-z0-9-]+$", name))])
    error_message = "Name at least one bucket, and start every bucket name with 'cold-archive-'."
  }
}

variable "monthly_budget_usd" {
  description = "Monthly S3 cost of the account, in USD, above which an email is sent."
  type        = number
}

variable "budget_alert_emails" {
  description = "Addresses that receive the budget alarm."
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.budget_alert_emails) > 0
    error_message = "Name at least one address, or the budget alarm reaches nobody."
  }
}
