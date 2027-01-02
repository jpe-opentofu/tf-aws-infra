# AWS account audit log archive

CloudTrail writes the management events of the account, from all regions, into a locked S3 bucket. S3 puts a notice for
each log file on the `aws-audit-log` queue, and one reader polls the queue and fetches the files. Nothing connects inward.

- Only this trail can add files. Digest files prove that no log file was changed.
- S3 writes who read the archive into a second bucket, `<bucket_name>-access`.
- The reader can only read files and remove their notices. After five failed reads a notice moves to
  `aws-audit-log-dlq`.
- Each new file is locked for `retention_days`. No file expires. The bucket policy refuses deletion and unlocking to
  everyone.

## Installation

Run `tofu init` in this folder.

## Usage

The budget sends an email when all parts with the tag `Purpose=audit` cost more than `monthly_budget_usd` in a month.
It counts nothing until the account owner activates the tag `Purpose` in the billing console, under
**Cost allocation tags**.

Run `tofu test` for the offline test.
