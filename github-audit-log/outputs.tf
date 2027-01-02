output "github_stream" {
  description = "The three values for GitHub's Amazon S3 stream form with OpenID Connect"
  value = {
    region   = var.aws_region
    bucket   = aws_s3_bucket.archive.bucket
    arn_role = aws_iam_role.writer.arn
  }
}

output "reader" {
  description = "Role and queue for the reader"
  value       = { role_arn = aws_iam_role.reader.arn, queue_url = aws_sqs_queue.files.url }
}
