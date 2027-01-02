variable "aws_region" {
  description = "AWS region of the provider session"
  type        = string
  default     = "us-east-2"
}

variable "broker_user_name" {
  description = "Existing IAM user that may assume the roles"
  type        = string
}

variable "boundary_policy_name" {
  description = "Existing permissions boundary attached to both roles"
  type        = string
}
