# AWS Provider Configuration

variable "aws_region" {
  description = "AWS region for all AWS resources"
  type        = string
  default     = "us-east-1"

  validation {
    condition     = can(regex("^[a-z]{2}-[a-z]+-[0-9]{1}$", var.aws_region))
    error_message = "AWS region must be a valid region identifier (e.g., us-east-1)."
  }
}

variable "openbao_aws_mount" {
  description = "OpenBao AWS secrets-engine mount used by Terrakube jobs"
  type        = string
  default     = "aws"
}

variable "openbao_aws_role" {
  description = "OpenBao AWS role that mints the least-privilege Route53 session"
  type        = string
  default     = "tf-proxmox"
}

variable "openbao_aws_ttl" {
  description = "Lifetime requested for the per-run AWS STS session"
  type        = string
  default     = "1h"
}

# Route53 Configuration

variable "route53_zone_id" {
  description = "Route53 hosted zone ID for DNS record management"
  type        = string

  validation {
    condition     = can(regex("^Z[A-Z0-9]+$", var.route53_zone_id))
    error_message = "Route53 zone ID must start with 'Z' followed by alphanumeric characters."
  }
}

variable "dns_ttl" {
  description = "DNS TTL of the records in seconds"
  type        = number
  default     = 300

  validation {
    condition     = var.dns_ttl >= 60 && var.dns_ttl <= 86400
    error_message = "DNS TTL must be between 60 seconds (1 minute) and 86400 seconds (24 hours)."
  }
}

# Service-alias CNAMEs at the public zone apex (name label -> target FQDN).
# Values are supplied as a typed Terrakube workspace input; no hostname literal
# is committed here.
variable "route53_cnames" {
  description = "Map of service-alias CNAME records: record label (relative to the zone) -> target FQDN"
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for label, target in var.route53_cnames :
      can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", lower(label)))
      && can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*\\.?$", lower(target)))
    ])
    error_message = "Every CNAME entry must be a single record label mapped to a valid FQDN (optional trailing dot)."
  }
}

# Host A records at the public zone apex (name label -> IPv4 address). Values
# come from a typed Terrakube workspace input — no
# hostname or IP literal is ever committed here. This is the terminal record a
# service_cnames entry (e.g. llm-large) resolves to, and the only DNS source
# both internal (Technitium-forwarded) and external resolvers agree on.
variable "route53_a_records" {
  description = "Map of host A records: record label (relative to the zone) -> IPv4 address"
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for label, ip in var.route53_a_records :
      can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", lower(label))) && can(cidrnetmask("${ip}/32"))
    ])
    error_message = "Every A-record entry must be a single record label mapped to a valid IPv4 address."
  }
}

# Cold archive

variable "enable_cold_archive" {
  description = "Manage the cold archive buckets. Needs the roles from bootstrap/cold-archive-roles."
  type        = bool
  default     = false
}

variable "openbao_cold_archive_role" {
  description = "OpenBao AWS role that mints the session managing the cold archive buckets"
  type        = string
  default     = "cold-archive-deployer"
}

variable "cold_archive_bucket_names" {
  description = "Names of the cold archive buckets"
  type        = set(string)
  default     = []
}

variable "cold_archive_monthly_budget_usd" {
  description = "Monthly S3 cost of the account, in USD, above which an email is sent"
  type        = number
  default     = 10
}

variable "cold_archive_budget_alert_emails" {
  description = "Addresses that receive the budget alarm"
  type        = list(string)
  default     = []
  sensitive   = true
}
