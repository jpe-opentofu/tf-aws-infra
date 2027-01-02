output "role_arns" {
  description = "ARNs of the two roles, for the matching OpenBao AWS roles"
  value       = { for name, role in aws_iam_role.this : name => role.arn }
}
