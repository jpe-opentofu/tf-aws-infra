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
      version = "6.75.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "2.8.1"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.9.1"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

# Terrakube exchanges its per-run workload identity for VAULT_TOKEN.
provider "vault" {
  skip_child_token = true
}

ephemeral "vault_aws_access_credentials" "deployer" {
  mount  = "aws"
  role   = "github-events-deployer"
  type   = "sts"
  region = var.aws_region
}

provider "aws" {
  region     = var.aws_region
  access_key = ephemeral.vault_aws_access_credentials.deployer.access_key
  secret_key = ephemeral.vault_aws_access_credentials.deployer.secret_key
  token      = ephemeral.vault_aws_access_credentials.deployer.security_token
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_kms_key" "github_events" {
  key_id = "alias/github-events"
}

locals {
  name = "github-events"
  iam  = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}"
}

resource "random_password" "hmac_secret" {
  length           = 64
  override_special = "-_=+"
}

resource "aws_ssm_parameter" "hmac_secret" {
  name   = "/${local.name}/hmac-secret"
  type   = "SecureString"
  value  = random_password.hmac_secret.result
  key_id = data.aws_kms_key.github_events.arn
}

resource "aws_sqs_queue" "dlq" {
  name                              = "${local.name}-dlq"
  message_retention_seconds         = 1209600
  kms_master_key_id                 = data.aws_kms_key.github_events.arn
  kms_data_key_reuse_period_seconds = 3600
}

resource "aws_sqs_queue" "main" {
  name                              = local.name
  message_retention_seconds         = 345600
  kms_master_key_id                 = data.aws_kms_key.github_events.arn
  kms_data_key_reuse_period_seconds = 3600

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 5
  })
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
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = data.aws_kms_key.github_events.arn
      },
      {
        Effect   = "Allow"
        Action   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
        Resource = "*"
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
      }, {
      Effect   = "Allow"
      Action   = "kms:Decrypt"
      Resource = data.aws_kms_key.github_events.arn
    }]
  })
}

data "archive_file" "intake" {
  type        = "zip"
  source_file = "${path.module}/lambda/handler.py"
  output_path = "${path.module}/.terraform/handler.zip"
}

resource "aws_lambda_function" "intake" {
  #checkov:skip=CKV_AWS_116: The URL calls the function synchronously; a failed delivery is answered with an error and GitHub keeps it for a redelivery.
  #checkov:skip=CKV_AWS_117: The function reaches only public AWS endpoints, no private resource.
  #checkov:skip=CKV_AWS_272: The code comes from this repository through the reviewed plan; no other publisher exists.
  function_name                  = local.name
  role                           = aws_iam_role.runtime["producer"].arn
  kms_key_arn                    = data.aws_kms_key.github_events.arn
  runtime                        = "python3.13"
  handler                        = "handler.handler"
  filename                       = data.archive_file.intake.output_path
  source_code_hash               = data.archive_file.intake.output_base64sha256
  timeout                        = 10
  memory_size                    = 128
  reserved_concurrent_executions = 5

  # Traces carry the errors, so the function has no log group.
  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      QUEUE_URL         = aws_sqs_queue.main.url
      HMAC_SECRET_PARAM = aws_ssm_parameter.hmac_secret.name
    }
  }

  depends_on = [aws_iam_role_policy.producer]
}

resource "aws_lambda_function_url" "intake" {
  #checkov:skip=CKV_AWS_258: GitHub cannot sign with IAM; the function checks the HMAC signature of every delivery.
  function_name      = aws_lambda_function.intake.function_name
  authorization_type = "NONE"
}

resource "vault_kv_secret_v2" "signing" {
  mount     = "secrets-external"
  name      = var.vault_secret_path
  data_json = jsonencode({ hmac_secret = random_password.hmac_secret.result })
}

resource "vault_kv_secret_v2" "endpoint" {
  mount = "config"
  name  = var.vault_secret_path
  data_json = jsonencode({
    function_url = aws_lambda_function_url.intake.function_url
    queue_url    = aws_sqs_queue.main.url
  })
}
