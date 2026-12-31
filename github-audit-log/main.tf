# Archive of the GitHub enterprise audit log. GitHub adds files, S3 puts a notice
# for each on a queue, and one reader fetches them. Nothing connects inward.
#
# Applied by hand, state in Terrakube: no automation login can change the lock.
terraform {
  required_version = ">= 1.10"

  cloud {
    workspaces {
      name = "aws-github-audit-log"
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

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Group       = var.group
      Application = "github"
      Purpose     = "audit"
      Environment = "production"
      ManagedBy   = "OpenTofu"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  name   = "github-audit-log"
  iam    = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
  issuer = "oidc-configuration.audit-log.githubusercontent.com"

  # Policy statements of both buckets.
  deny = {
    for name, arn in { archive = aws_s3_bucket.archive.arn, access = aws_s3_bucket.access.arn } : name => [
      {
        Sid       = "DenyPlainHttp"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [arn, "${arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
      {
        # Expiry by the lifecycle rule is S3's own and not affected.
        Sid       = "DenyDeletionAndUnlocking"
        Effect    = "Deny"
        Principal = "*"
        Action = [
          "s3:BypassGovernanceRetention",
          "s3:DeleteObject",
          "s3:DeleteObjectVersion",
          "s3:PutObjectLegalHold",
          "s3:PutObjectRetention",
        ]
        Resource = "${arn}/*"
      },
    ]
  }
}

resource "aws_s3_bucket" "archive" {
  #checkov:skip=CKV_AWS_144: The search copy is the second copy; replication would double the cost.
  #checkov:skip=CKV_AWS_145: S3-managed keys encrypt at no cost, and no deleted key can make the archive unreadable.
  bucket              = var.bucket_name
  object_lock_enabled = true
}

resource "aws_s3_bucket_public_access_block" "archive" {
  bucket                  = aws_s3_bucket.archive.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "archive" {
  bucket = aws_s3_bucket.archive.id
  versioning_configuration {
    status = "Enabled"
  }
}

# S3-managed keys encrypt at no cost, and no deleted key can make the archive unreadable.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "archive" {
  bucket = aws_s3_bucket.archive.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_object_lock_configuration" "archive" {
  bucket = aws_s3_bucket.archive.id
  rule {
    default_retention {
      mode = "GOVERNANCE"
      days = var.retention_days
    }
  }
  depends_on = [aws_s3_bucket_versioning.archive]
}

resource "aws_s3_bucket_lifecycle_configuration" "archive" {
  bucket = aws_s3_bucket.archive.id
  rule {
    id     = "expire"
    status = "Enabled"
    filter {}
    expiration {
      days = var.retention_days
    }
    noncurrent_version_expiration {
      noncurrent_days = 1
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [aws_s3_bucket_versioning.archive]
}

resource "aws_s3_bucket_policy" "archive" {
  bucket = aws_s3_bucket.archive.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.deny["archive"]
  })
  depends_on = [aws_s3_bucket_public_access_block.archive]
}

# Who read the archive. S3 cannot deliver access logs into a bucket with a default lock.
#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "access" {
  #checkov:skip=CKV_AWS_18: This bucket receives the access logs; logging it into itself would never end.
  #checkov:skip=CKV_AWS_144: One copy is enough for access logs; replication would double the cost.
  #checkov:skip=CKV_AWS_145: S3-managed keys encrypt at no cost, and no deleted key can make the logs unreadable.
  #checkov:skip=CKV2_AWS_62: Nothing reads a new access log at once, so no notice is needed.
  bucket = "${var.bucket_name}-access"
}

resource "aws_s3_bucket_public_access_block" "access" {
  bucket                  = aws_s3_bucket.access.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "access" {
  bucket = aws_s3_bucket.access.id
  versioning_configuration {
    status = "Enabled"
  }
}

# S3-managed keys encrypt at no cost, and no deleted key can make the logs unreadable.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "access" {
  bucket = aws_s3_bucket.access.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "access" {
  bucket = aws_s3_bucket.access.id
  rule {
    id     = "expire"
    status = "Enabled"
    filter {}
    expiration {
      days = var.retention_days
    }
    noncurrent_version_expiration {
      noncurrent_days = 1
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [aws_s3_bucket_versioning.access]
}

resource "aws_s3_bucket_policy" "access" {
  bucket = aws_s3_bucket.access.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(local.deny["access"], [{
      Sid       = "AllowAccessLogDelivery"
      Effect    = "Allow"
      Principal = { Service = "logging.s3.amazonaws.com" }
      Action    = "s3:PutObject"
      Resource  = "${aws_s3_bucket.access.arn}/*"
      Condition = {
        ArnEquals    = { "aws:SourceArn" = aws_s3_bucket.archive.arn }
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }])
  })
  depends_on = [aws_s3_bucket_public_access_block.access]
}

resource "aws_s3_bucket_logging" "archive" {
  bucket        = aws_s3_bucket.archive.id
  target_bucket = aws_s3_bucket.access.id
  target_prefix = "archive/"
  depends_on    = [aws_s3_bucket_policy.access]
}

resource "aws_sqs_queue" "failed" {
  name                      = "${local.name}-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "files" {
  name                       = local.name
  message_retention_seconds  = 1209600
  receive_wait_time_seconds  = 20
  visibility_timeout_seconds = 600
  sqs_managed_sse_enabled    = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.failed.arn
    maxReceiveCount     = 5
  })
}

resource "aws_sqs_queue_policy" "files" {
  queue_url = aws_sqs_queue.files.url
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = "sqs:SendMessage"
      Resource  = aws_sqs_queue.files.arn
      Condition = {
        ArnEquals    = { "aws:SourceArn" = aws_s3_bucket.archive.arn }
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

resource "aws_s3_bucket_notification" "archive" {
  bucket = aws_s3_bucket.archive.id
  queue {
    queue_arn     = aws_sqs_queue.files.arn
    events        = ["s3:ObjectCreated:*"]
    filter_suffix = ".json.log.gz"
  }
  depends_on = [aws_sqs_queue_policy.files]
}

resource "aws_iam_role" "writer" {
  name                 = "${local.name}-writer"
  description          = "GitHub adds audit log files"
  permissions_boundary = "${local.iam}:policy/${var.boundary_policy_name}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "${local.iam}:oidc-provider/${local.issuer}" }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.issuer}:aud" = "sts.amazonaws.com"
          "${local.issuer}:sub" = "https://github.com/${var.enterprise_slug}"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "writer" {
  name = aws_iam_role.writer.name
  role = aws_iam_role.writer.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "s3:PutObject"
      Resource = "${aws_s3_bucket.archive.arn}/*"
    }]
  })
}

resource "aws_iam_role" "reader" {
  name                 = "${local.name}-reader"
  description          = "Reads audit log files and removes their queue notices"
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

resource "aws_iam_role_policy" "reader" {
  name = aws_iam_role.reader.name
  role = aws_iam_role.reader.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${aws_s3_bucket.archive.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes",
          "sqs:GetQueueUrl", "sqs:ReceiveMessage",
        ]
        Resource = aws_sqs_queue.files.arn
      },
    ]
  })
}

output "github_stream" {
  description = "The three values for GitHub's Amazon S3 stream form with OpenID Connect"
  value = {
    region   = var.aws_region
    bucket   = aws_s3_bucket.archive.bucket
    arn_role = aws_iam_role.writer.arn
  }
}

output "reader" {
  description = "Role and queue for the reader"
  value       = { role_arn = aws_iam_role.reader.arn, queue_url = aws_sqs_queue.files.url }
}
