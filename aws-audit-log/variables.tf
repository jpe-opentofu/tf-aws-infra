variable "aws_region" {
  description = "AWS region of the trail, the bucket and the queue"
  type        = string
  default     = "us-east-2"
}

variable "bucket_name" {
  description = "Globally unique name of the archive bucket"
  type        = string
}

variable "broker_user_name" {
  description = "Existing IAM user that may assume the reader role"
  type        = string
}

variable "boundary_policy_name" {
  description = "Existing permissions boundary attached to the reader role"
  type        = string
}

variable "retention_days" {
  description = "Days each file is locked. It is deleted after them"
  type        = number
  default     = 1095
}

variable "monthly_budget_usd" {
  description = "Monthly cost of all audit log archives, in USD, above which an email is sent"
  type        = number
  default     = 5
}

variable "budget_alert_emails" {
  description = "Addresses that receive the budget alarm"
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.budget_alert_emails) > 0
    error_message = "Name at least one address, or the budget alarm reaches nobody."
  }
}

variable "group" {
  description = "Group that owns the parts, set as their Group tag"
  type        = string
  default     = "security"

  validation {
    condition = contains([
      "proxmox", "networking", "security", "database", "storage", "cicd", "observability", "productivity",
      "llm", "hermes", "agents", "automation", "media", "smarthome", "business", "workstation",
    ], var.group)
    error_message = "The group must be one of the 16 groups."
  }
}
