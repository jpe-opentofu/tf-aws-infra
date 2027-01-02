variable "aws_region" {
  description = "AWS region of the bucket and the queue"
  type        = string
  default     = "us-east-2"
}

variable "bucket_name" {
  description = "Globally unique name of the archive bucket"
  type        = string
}

variable "enterprise_slug" {
  description = "GitHub enterprise slug as in its URL, case-sensitive"
  type        = string
}

variable "broker_user_name" {
  description = "Existing IAM user that may assume the reader role"
  type        = string
}

variable "boundary_policy_name" {
  description = "Existing permissions boundary attached to both roles"
  type        = string
}

variable "retention_days" {
  description = "Days each file is locked. It is deleted after them"
  type        = number
  default     = 1095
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
