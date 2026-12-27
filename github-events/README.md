# GitHub organization events

`bootstrap/github-events-role/` creates the deployer for `broker_user_name` in a separate, hand-applied root.
Both roots use the same `aws_region` and `boundary_policy_name`.

`github-events/` verifies webhook signatures and sends one repository record per accepted delivery to SQS.
It accepts pull requests, submitted or dismissed reviews, and completed check suites off the default branch.
The consumer role polls the `github-events` queue. Messages move to `github-events-dlq` after five receives.
At `vault_secret_path`, the `secrets-external` mount holds `hmac_secret` and the `config` mount holds `function_url` and `queue_url`.

Run `python3 -m unittest` in `github-events/lambda/` for the offline tests.
