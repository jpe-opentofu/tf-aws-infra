terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The writer cannot delete, and versioning keeps the earlier copy when it
# overwrites an object.
resource "aws_s3_bucket" "archive" {
  #checkov:skip=CKV_AWS_144: The bucket is itself the second copy of write-once files; the first copy is in another store.
  #checkov:skip=CKV_AWS_145: The files are encrypted before the upload, so S3 encrypts with its own keys and no KMS key is needed.
  #checkov:skip=CKV_AWS_18: Access needs a short-lived session from OpenBao, whose audit log records every session it issues.
  for_each = var.bucket_names

  bucket = each.value

  # Set here and not in the provider: the access role may tag buckets only.
  tags = {
    Group       = "storage"
    Application = "restic"
    Purpose     = "backup"
    Environment = "production"
    ManagedBy   = "OpenTofu"
  }

  # The cost alarm exists before the first bucket does.
  depends_on = [aws_budgets_budget.s3]

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "archive" {
  for_each = aws_s3_bucket.archive

  bucket = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "archive" {
  for_each = aws_s3_bucket.archive

  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "archive" {
  for_each = aws_s3_bucket.archive

  bucket = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_notification" "archive" {
  for_each = aws_s3_bucket.archive

  bucket      = each.value.id
  eventbridge = true
}

resource "aws_s3_bucket_lifecycle_configuration" "archive" {
  for_each = aws_s3_bucket.archive

  bucket = each.value.id
  rule {
    id     = "replaced-versions"
    status = "Enabled"
    filter {}

    # Deep Archive bills at least 180 days, so an earlier expiry saves nothing.
    noncurrent_version_expiration {
      noncurrent_days = 180
    }
    expiration {
      expired_object_delete_marker = true
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # Rules for replaced versions need versioning switched on first.
  depends_on = [aws_s3_bucket_versioning.archive]
}

# Covers all S3 use of the account, because a budget can filter by service
# without any setup in the billing console.
resource "aws_budgets_budget" "s3" {
  name         = "cold-archive-s3"
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = var.monthly_budget_usd
  limit_unit   = "USD"

  cost_filter {
    name   = "Service"
    values = ["Amazon Simple Storage Service"]
  }

  dynamic "notification" {
    for_each = toset(["ACTUAL", "FORECASTED"])
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = 100
      threshold_type             = "PERCENTAGE"
      notification_type          = notification.value
      subscriber_email_addresses = var.budget_alert_emails
    }
  }
}
