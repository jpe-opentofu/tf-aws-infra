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
    defaults = { arn = "arn:aws:sqs:us-east-2:111111111111:github-audit-log" }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::111111111111:oidc-provider/example" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111111111111:role/example" }
  }
}

variables {
  bucket_name          = "example-audit"
  enterprise_slug      = "Example"
  broker_user_name     = "example-broker"
  boundary_policy_name = "example-boundary"
}

run "github_adds_and_the_reader_reads" {
  assert {
    condition     = jsondecode(aws_iam_role_policy.writer.policy).Statement[*].Action == ["s3:PutObject"]
    error_message = "GitHub may only add files."
  }
  assert {
    condition = (
      jsondecode(aws_iam_role.writer.assume_role_policy).Statement[0].Condition.StringEquals
      ["oidc-configuration.audit-log.githubusercontent.com:sub"] == "https://github.com/Example"
    )
    error_message = "Only the named enterprise may assume the writer role."
  }
  assert {
    condition = alltrue([
      for action in flatten(jsondecode(aws_iam_role_policy.reader.policy).Statement[*].Action) :
      action == "s3:GetObject" || startswith(action, "sqs:")
    ])
    error_message = "The reader may not write to the bucket."
  }
  assert {
    condition = (
      aws_s3_bucket_object_lock_configuration.archive.rule[0].default_retention[0].days ==
      aws_s3_bucket_lifecycle_configuration.archive.rule[0].expiration[0].days
    )
    error_message = "A file expires when its lock ends."
  }
}
