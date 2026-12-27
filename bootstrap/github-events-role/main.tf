terraform {
  required_version = ">= 1.11"

  cloud {
    workspaces {
      name = "aws-github-events-role"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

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

provider "aws" {
  region = var.aws_region
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  account   = data.aws_caller_identity.current.account_id
  partition = data.aws_partition.current.partition
  iam       = "arn:${local.partition}:iam::${local.account}"
  boundary  = "${local.iam}:policy/${var.boundary_policy_name}"
  producer  = "${local.iam}:role/github-events-producer"
  roles     = [local.producer, "${local.iam}:role/github-events-consumer"]
  regional  = "${var.aws_region}:${local.account}"
  queue     = "arn:${local.partition}:sqs:${local.regional}:github-events"
}

resource "aws_kms_key" "github_events" {
  description         = "Customer managed key for GitHub webhook resources"
  enable_key_rotation = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "Enable account IAM policies"
      Effect    = "Allow"
      Principal = { AWS = "${local.iam}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

resource "aws_kms_alias" "github_events" {
  name          = "alias/github-events"
  target_key_id = aws_kms_key.github_events.key_id
}

resource "aws_iam_role" "deployer" {
  name                 = "github-events-deployer"
  permissions_boundary = local.boundary

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "${local.iam}:user/${var.broker_user_name}" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "deployer" {
  name = aws_iam_role.deployer.name
  role = aws_iam_role.deployer.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = "iam:CreateRole"
        Resource  = local.roles
        Condition = { ArnEquals = { "iam:PermissionsBoundary" = local.boundary } }
      },
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole", "iam:DeleteRole", "iam:UpdateAssumeRolePolicy",
          "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole",
          "iam:GetRolePolicy", "iam:PutRolePolicy", "iam:DeleteRolePolicy"
        ]
        Resource = local.roles
      },
      {
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = local.producer
        Condition = { StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" } }
      },
      {
        Effect = "Allow"
        Action = [
          "lambda:CreateFunction", "lambda:GetFunction", "lambda:DeleteFunction",
          "lambda:GetFunctionConfiguration", "lambda:UpdateFunctionConfiguration", "lambda:UpdateFunctionCode",
          "lambda:GetFunctionConcurrency", "lambda:PutFunctionConcurrency",
          "lambda:ListVersionsByFunction", "lambda:GetFunctionCodeSigningConfig", "lambda:ListTags",
          "lambda:CreateFunctionUrlConfig", "lambda:GetFunctionUrlConfig", "lambda:UpdateFunctionUrlConfig",
          "lambda:DeleteFunctionUrlConfig", "lambda:AddPermission"
        ]
        Resource = "arn:${local.partition}:lambda:${local.regional}:function:github-events"
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:CreateQueue", "sqs:GetQueueAttributes", "sqs:SetQueueAttributes", "sqs:ListQueueTags", "sqs:DeleteQueue"]
        Resource = [local.queue, "${local.queue}-dlq"]
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:PutParameter", "ssm:GetParameter", "ssm:ListTagsForResource", "ssm:DeleteParameter"]
        Resource = "arn:${local.partition}:ssm:${local.regional}:parameter/github-events/hmac-secret"
      },
      {
        Effect   = "Allow"
        Action   = "ssm:DescribeParameters"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt"]
        Resource = aws_kms_key.github_events.arn
      },
      {
        Effect   = "Allow"
        Action   = "kms:CreateGrant"
        Resource = aws_kms_key.github_events.arn
        Condition = {
          Bool = { "kms:GrantIsForAWSResource" = true }
        }
      },
      {
        Effect   = "Allow"
        Action   = "kms:ListAliases"
        Resource = "*"
      }
    ]
  })
}

output "role_arn" {
  description = "ARN of the GitHub events deployer"
  value       = aws_iam_role.deployer.arn
}
