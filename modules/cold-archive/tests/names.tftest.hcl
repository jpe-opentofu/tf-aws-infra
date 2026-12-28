# The access roles cover only this prefix, so another name fails in the plan
# instead of halfway through an apply.

mock_provider "aws" {}

run "refuses_a_name_outside_the_prefix" {
  command = plan

  variables {
    bucket_names        = ["example-bucket"]
    monthly_budget_usd  = 1
    budget_alert_emails = ["alerts@example.com"]
  }

  expect_failures = [var.bucket_names]
}
