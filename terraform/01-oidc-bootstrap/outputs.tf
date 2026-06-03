output "github_actions_role_arn" {
  description = "Set this as the GitHub Actions secret AWS_OIDC_ROLE_ARN."
  value       = aws_iam_role.github_actions.arn
}

output "oidc_provider_arn" {
  description = "ARN of the GitHub OIDC provider in this account."
  value       = aws_iam_openid_connect_provider.github.arn
}
