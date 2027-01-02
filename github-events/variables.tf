variable "aws_region" {
  description = "AWS region for the webhook resources"
  type        = string
  default     = "us-east-2"
}

variable "boundary_policy_name" {
  description = "Existing permissions boundary for the producer and consumer"
  type        = string
}

variable "vault_secret_path" {
  description = "KV v2 subpath for the signing secret, the function URL and the queue URL"
  type        = string
}
