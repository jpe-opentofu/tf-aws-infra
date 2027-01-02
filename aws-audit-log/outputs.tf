output "reader" {
  description = "Role and queue for the reader"
  value       = { role_arn = aws_iam_role.reader.arn, queue_url = aws_sqs_queue.files.url }
}
