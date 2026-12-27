terraform {
  required_version = ">= 1.11"

  cloud {
    workspaces {
      name = "aws-github-events"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "~> 5.10"
    }
  }
}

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
  description = "KV v2 subpath for the signing secret and function URL"
  type        = string
}

provider "aws" {
  region = var.aws_region
}

provider "vault" {
  skip_child_token = true
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  name = "github-events"
  iam  = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
}

resource "random_password" "hmac_secret" {
  length           = 64
  override_special = "-_=+"
}

resource "aws_ssm_parameter" "hmac_secret" {
  name  = "/${local.name}/hmac-secret"
  type  = "SecureString"
  value = random_password.hmac_secret.result
}

resource "aws_sqs_queue" "dlq" {
  name                      = "${local.name}-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "main" {
  name                      = local.name
  message_retention_seconds = 345600
  sqs_managed_sse_enabled   = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 5
  })
}

resource "aws_cloudwatch_log_group" "intake" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = 7
}

resource "aws_iam_role" "runtime" {
  for_each = {
    producer = { Service = "lambda.amazonaws.com" }
    consumer = { AWS = "${local.iam}:root" }
  }

  name                 = "${local.name}-${each.key}"
  permissions_boundary = "${local.iam}:policy/${var.boundary_policy_name}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = each.value
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "producer" {
  name = local.name
  role = aws_iam_role.runtime["producer"].name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.main.arn
      },
      {
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = aws_ssm_parameter.hmac_secret.arn
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.intake.arn}:*"
      }
    ]
  })
}

resource "aws_iam_role_policy" "consumer" {
  name = local.name
  role = aws_iam_role.runtime["consumer"].name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:GetQueueUrl"]
      Resource = aws_sqs_queue.main.arn
    }]
  })
}

data "archive_file" "intake" {
  type        = "zip"
  source_file = "${path.module}/lambda/handler.py"
  output_path = "${path.module}/.terraform/handler.zip"
}

resource "aws_lambda_function" "intake" {
  function_name                  = local.name
  role                           = aws_iam_role.runtime["producer"].arn
  runtime                        = "python3.13"
  handler                        = "handler.handler"
  filename                       = data.archive_file.intake.output_path
  source_code_hash               = data.archive_file.intake.output_base64sha256
  timeout                        = 10
  memory_size                    = 128
  reserved_concurrent_executions = 5

  environment {
    variables = {
      QUEUE_URL         = aws_sqs_queue.main.url
      HMAC_SECRET_PARAM = aws_ssm_parameter.hmac_secret.name
    }
  }

  depends_on = [aws_iam_role_policy.producer]
}

resource "aws_lambda_function_url" "intake" {
  function_name      = aws_lambda_function.intake.function_name
  authorization_type = "NONE"
}

resource "vault_kv_secret_v2" "signing" {
  mount     = "secrets-external"
  name      = var.vault_secret_path
  data_json = jsonencode({ hmac_secret = random_password.hmac_secret.result })
}

resource "vault_kv_secret_v2" "endpoint" {
  mount     = "config"
  name      = var.vault_secret_path
  data_json = jsonencode({ function_url = aws_lambda_function_url.intake.function_url })
}
