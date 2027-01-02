# AWS Infrastructure

OpenTofu for AWS. Each folder below is a root with its own state in Terrakube.

| Folder | Workspace | Manages | Applied |
| --- | --- | --- | --- |
| `.` | `tofu-proxmox-aws-infra` | Route53 records, and with `enable_cold_archive` the backup buckets | in Terrakube |
| `github-events` | `aws-github-events` | the webhook intake and its queue | in Terrakube |
| `github-audit-log` | `aws-github-audit-log` | the archive of the GitHub audit log | by hand |
| `aws-audit-log` | `aws-account-audit-log` | the archive of the AWS account's audit log | by hand |
| `bootstrap/cold-archive-roles` | `aws-cold-archive-roles` | the access roles of the backup buckets | by hand |
| `bootstrap/github-events-role` | `aws-github-events-role` | the access role of `github-events` | by hand |

In Terrakube, the workload identity obtains a short-lived OpenBao token. The Vault provider of the root then requests
ephemeral AWS STS credentials from `aws/creds/tf-proxmox`; no AWS access key is stored in state or workspace
variables. Record definitions are typed Terrakube inputs.

## Installation

```bash
tofu init -backend=false
```

## Usage

```bash
tofu validate
```

`github-audit-log`, `aws-audit-log` and `modules/cold-archive` also have tests: run `tofu test` in the folder.
