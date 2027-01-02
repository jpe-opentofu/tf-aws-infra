terraform {
  required_version = ">= 1.11"

  # organization and hostname are intentionally omitted: OpenTofu reads them
  # from TF_CLOUD_ORGANIZATION / TF_CLOUD_HOSTNAME so this file carries no
  # environment-specific value.
  cloud {
    workspaces {
      name = "tofu-proxmox-aws-infra"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

# Terrakube exchanges its per-run workload identity for VAULT_TOKEN. OpenBao's
# AWS secrets engine then mints a short-lived STS session. The ephemeral block
# guarantees that the credentials are not persisted in a plan or state.
provider "vault" {
  skip_child_token = true
}

ephemeral "vault_aws_access_credentials" "route53" {
  mount  = var.openbao_aws_mount
  role   = var.openbao_aws_role
  type   = "sts"
  region = var.aws_region
  ttl    = var.openbao_aws_ttl
}

provider "aws" {
  region     = var.aws_region
  access_key = ephemeral.vault_aws_access_credentials.route53.access_key
  secret_key = ephemeral.vault_aws_access_credentials.route53.secret_key
  token      = ephemeral.vault_aws_access_credentials.route53.security_token
}

# Second session, for the cold archive buckets only.
ephemeral "vault_aws_access_credentials" "cold_archive" {
  count  = var.enable_cold_archive ? 1 : 0
  mount  = var.openbao_aws_mount
  role   = var.openbao_cold_archive_role
  type   = "sts"
  region = var.aws_region
  ttl    = var.openbao_aws_ttl
}

provider "aws" {
  alias      = "cold_archive"
  region     = var.aws_region
  access_key = var.enable_cold_archive ? one(ephemeral.vault_aws_access_credentials.cold_archive[*].access_key) : ephemeral.vault_aws_access_credentials.route53.access_key
  secret_key = var.enable_cold_archive ? one(ephemeral.vault_aws_access_credentials.cold_archive[*].secret_key) : ephemeral.vault_aws_access_credentials.route53.secret_key
  token      = var.enable_cold_archive ? one(ephemeral.vault_aws_access_credentials.cold_archive[*].security_token) : ephemeral.vault_aws_access_credentials.route53.security_token
}

# An ACME DNS-01 client that finds the zone by stripping one label needs these
# names directly under it.
resource "aws_route53_record" "service_cnames" {
  for_each = var.route53_cnames

  zone_id = var.route53_zone_id
  name    = each.key
  type    = "CNAME"
  ttl     = var.dns_ttl
  records = [each.value]
}

resource "aws_route53_record" "service_a_records" {
  #checkov:skip=CKV2_AWS_23: Targets are on-premises/LAN hosts with static IPs; AWS alias resource is architecturally inapplicable
  for_each = var.route53_a_records

  zone_id = var.route53_zone_id
  name    = each.key
  type    = "A"
  ttl     = var.dns_ttl
  records = [each.value]
}

moved {
  from = module.route53_records[0].aws_route53_record.service_cnames
  to   = aws_route53_record.service_cnames
}

moved {
  from = module.route53_records[0].aws_route53_record.service_a_records
  to   = aws_route53_record.service_a_records
}

# Cold archive buckets for encrypted backups. bootstrap/cold-archive-roles
# creates the two access roles; the flag stays off until they exist.
module "cold_archive" {
  count  = var.enable_cold_archive ? 1 : 0
  source = "./modules/cold-archive"
  providers = {
    aws = aws.cold_archive
  }

  bucket_names        = var.cold_archive_bucket_names
  monthly_budget_usd  = var.cold_archive_monthly_budget_usd
  budget_alert_emails = var.cold_archive_budget_alert_emails
}
