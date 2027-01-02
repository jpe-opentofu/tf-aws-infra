output "role_arn" {
  description = "ARN of the GitHub events deployer"
  value       = aws_iam_role.deployer.arn
}
