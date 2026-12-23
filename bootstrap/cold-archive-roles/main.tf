# The two access roles of the cold archive. The deployer manages the buckets and
# their budget; the writer adds encrypted backups. Neither has any IAM right.
#
# This root runs on a workstation with a short-lived admin session from the
# environment, so no Terrakube workspace holds an identity that can create
# roles. Terrakube keeps only the state.
terraform {
  required_version = ">= 1.10"

  cloud {
    workspaces {
      name = "aws-cold-archive-roles"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
  }
}

variable "aws_region" {
  description = "AWS region of the provider session"
  type        = string
  default     = "us-east-2"
}

variable "broker_user_name" {
  description = "Existing IAM user that may assume the roles"
  type        = string
  default     = "openbao-sts-broker"
}

variable "boundary_policy_name" {
  description = "Existing permissions boundary attached to both roles"
  type        = string
  default     = "openbao-iac-admin-boundary"
}

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  account   = data.aws_caller_identity.current.account_id
  partition = data.aws_partition.current.partition
  iam       = "arn:${local.partition}:iam::${local.account}"
  buckets   = "arn:${local.partition}:s3:::cold-archive-*"

  roles = {
    deployer = {
      description          = "Manages the cold archive buckets and their budget"
      max_session_duration = 3600
      statements = [
        {
          # Bucket ARNs only, so no object can be read or written. Bucket
          # policies and ACLs are left out: they could widen the writer.
          Sid    = "ManageArchiveBuckets"
          Effect = "Allow"
          Action = [
            "s3:CreateBucket",
            "s3:ListBucket",
            "s3:GetBucket*",
            "s3:GetAccelerateConfiguration",
            "s3:GetEncryptionConfiguration",
            "s3:GetLifecycleConfiguration",
            "s3:GetReplicationConfiguration",
            "s3:ListTagsForResource",
            "s3:PutBucketNotification",
            "s3:PutBucketPublicAccessBlock",
            "s3:PutBucketTagging",
            "s3:PutBucketVersioning",
            "s3:PutEncryptionConfiguration",
            "s3:PutLifecycleConfiguration",
            "s3:TagResource",
          ]
          Resource = [local.buckets]
        },
        {
          Sid      = "ManageArchiveBudget"
          Effect   = "Allow"
          Action   = ["budgets:ViewBudget", "budgets:ModifyBudget", "budgets:ListTagsForResource"]
          Resource = ["arn:${local.partition}:budgets::${local.account}:budget/cold-archive*"]
        },
      ]
    }
    writer = {
      description          = "Adds encrypted backups to the cold archive buckets"
      max_session_duration = 43200
      statements = [
        {
          Sid      = "ListArchiveBuckets"
          Effect   = "Allow"
          Action   = ["s3:ListBucket", "s3:GetBucketLocation", "s3:ListBucketMultipartUploads"]
          Resource = [local.buckets]
        },
        {
          Sid      = "AddAndReadObjects"
          Effect   = "Allow"
          Action   = ["s3:PutObject", "s3:GetObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"]
          Resource = ["${local.buckets}/*"]
        },
        {
          # restic removes its own lock file after each run. The buckets are
          # versioned, so this only hides the current version.
          Sid      = "RemoveResticLocks"
          Effect   = "Allow"
          Action   = ["s3:DeleteObject"]
          Resource = ["${local.buckets}/restic/*/locks/*"]
        },
      ]
    }
  }
}

resource "aws_iam_role" "this" {
  for_each = local.roles

  name                 = "cold-archive-${each.key}"
  description          = each.value.description
  max_session_duration = each.value.max_session_duration
  permissions_boundary = "${local.iam}:policy/${var.boundary_policy_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "${local.iam}:user/${var.broker_user_name}" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "this" {
  for_each = local.roles

  name   = "cold-archive-${each.key}"
  role   = aws_iam_role.this[each.key].name
  policy = jsonencode({ Version = "2012-10-17", Statement = each.value.statements })
}

output "role_arns" {
  description = "ARNs of the two roles, for the matching OpenBao AWS roles"
  value       = { for name, role in aws_iam_role.this : name => role.arn }
}
