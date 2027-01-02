variable "aws_region" {
  description = "AWS region for the webhook resources"
  type        = string
  default     = "us-east-2"
}

variable "broker_user_name" {
  description = "Existing IAM user that may assume the deployer role"
  type        = string
}

variable "boundary_policy_name" {
  description = "Existing permissions boundary for the deployer and runtime roles"
  type        = string
}
