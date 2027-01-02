mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111111111111" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::example-audit" }
  }
  mock_resource "aws_sqs_queue" {
    defaults = { arn = "arn:aws:sqs:us-east-2:111111111111:aws-audit-log" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/example" }
  }
}

variables {
  bucket_name          = "example-audit"
  broker_user_name     = "example-broker"
  boundary_policy_name = "example-boundary"
  budget_alert_emails  = ["alerts@example.com"]
}

run "only_this_trail_adds_and_the_reader_reads" {
  assert {
    condition = alltrue([
      for statement in jsondecode(aws_s3_bucket_policy.archive.policy).Statement :
      statement.Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:us-east-2:111111111111:trail/aws-audit-log"
      if statement.Effect == "Allow"
    ])
    error_message = "Only this trail may add files."
  }
  assert {
    condition     = aws_cloudtrail.account.is_multi_region_trail && aws_cloudtrail.account.enable_log_file_validation
    error_message = "The trail covers all regions and proves that its files are unchanged."
  }
  assert {
    condition = alltrue([
      for action in flatten(jsondecode(aws_iam_role_policy.reader.policy).Statement[*].Action) :
      action == "s3:GetObject" || startswith(action, "sqs:")
    ])
    error_message = "The reader may not write to the bucket."
  }
  assert {
    condition = alltrue([
      for rule in concat(
        aws_s3_bucket_lifecycle_configuration.archive.rule,
        aws_s3_bucket_lifecycle_configuration.access.rule,
      ) : length(rule.expiration) == 0 && length(rule.noncurrent_version_expiration) == 0
    ])
    error_message = "No file expires."
  }
  assert {
    condition     = aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days == var.retention_days
    error_message = "A new file is locked for retention_days."
  }
}

run "an_unknown_group_is_refused" {
  command = plan

  variables {
    group = "example"
  }

  expect_failures = [var.group]
}
