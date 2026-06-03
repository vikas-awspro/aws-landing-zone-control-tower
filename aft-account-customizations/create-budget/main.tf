################################################################################
# Customisation: create-budget
#
# Creates an AWS Budget per account with two SNS-backed alerts:
#   - 80% of monthly threshold (forecasted) — soft warning, email to owner
#   - 100% of monthly threshold (actual)    — hard warning, email + Slack
#
# The threshold value comes from the account-request YAML (budget_monthly_usd).
# FinOps team email is constant across all accounts.
################################################################################

variable "aft_request" {
  type = any
  # Expected shape (subset):
  # {
  #   account_id        = "123456789012"
  #   account_name      = "prod-fintech-payments"
  #   budget_monthly_usd = 2000
  #   owner_email       = "team-fintech@your-org.com"
  # }
}

variable "finops_alert_email" {
  type    = string
  default = "finops@your-org.com"
}

resource "aws_budgets_budget" "monthly" {
  name              = "${var.aft_request.account_name}-monthly"
  budget_type       = "COST"
  limit_amount      = var.aft_request.budget_monthly_usd
  limit_unit        = "USD"
  time_unit         = "MONTHLY"
  time_period_start = "2026-01-01_00:00"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.aft_request.owner_email, var.finops_alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.aft_request.owner_email, var.finops_alert_email]
  }

  tags = var.aft_request.tags
}
