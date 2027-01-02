# GitHub audit log archive

GitHub streams the enterprise audit log into a locked S3 bucket. S3 puts a notice for each file on the
`github-audit-log` queue, and one reader polls the queue and fetches the files. Nothing connects inward.

- GitHub signs in with OpenID Connect and can only add files.
- S3 writes who read the archive into a second bucket, `<bucket_name>-access`.
- The reader can only read files and remove their notices. After five failed reads a notice moves to
  `github-audit-log-dlq`.
- Each new file is locked for `retention_days`. No file expires. The bucket policy refuses deletion and unlocking to
  everyone.

## Installation

Run `tofu init` in this folder.

## Usage

The account owner adds GitHub's login provider once by hand, in IAM under **Identity providers**: type OpenID
Connect, URL `https://oidc-configuration.audit-log.githubusercontent.com`, audience `sts.amazonaws.com`.

Set up the stream after that and the apply: in the enterprise settings, open **Audit log > Log streaming >
Configure stream > Amazon S3**, choose **OpenID Connect**, and enter the three values of the `github_stream` output.
**Check endpoint** must succeed before you save.

Run `tofu test` for the offline test.
