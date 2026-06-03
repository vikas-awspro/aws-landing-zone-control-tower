################################################################################
# AFT Global Customisations
#
# Run once in the Audit account and once in the management account when AFT
# bootstraps. Provides cross-account services that EVERY new account benefits
# from but only need to be configured once organisation-wide.
#
# Contents:
#   1. GuardDuty: delegated admin -> Audit account, org-wide auto-enable
#   2. Security Hub: delegated admin -> Audit account, finding aggregator
#   3. Config: organisation aggregator in Audit account, CIS conformance pack
#   4. IAM Identity Center: 7 permission sets shared across all accounts
#   5. IAM Access Analyzer: org-wide analyser in Audit account
################################################################################

# ── GuardDuty delegated admin → Audit account ───────────────────────────────
# This call is made from the MANAGEMENT account. AFT runs the global module in
# the management account context.
resource "aws_guardduty_organization_admin_account" "audit" {
  admin_account_id = var.audit_account_id
}

# ── Security Hub delegated admin → Audit account ────────────────────────────
resource "aws_securityhub_organization_admin_account" "audit" {
  admin_account_id = var.audit_account_id

  depends_on = [aws_guardduty_organization_admin_account.audit] # serialise admin assignments
}

# ── IAM Access Analyzer delegated admin → Audit account ─────────────────────
resource "aws_organizations_delegated_administrator" "access_analyzer" {
  account_id        = var.audit_account_id
  service_principal = "access-analyzer.amazonaws.com"
}

# ── Permission sets — created once, assigned per-account via the
#     `assign-permission-sets` per-account customisation ────────────────────
data "aws_ssoadmin_instances" "main" {}

locals {
  identity_store_id = data.aws_ssoadmin_instances.main.identity_store_ids[0]
  sso_instance_arn  = data.aws_ssoadmin_instances.main.arns[0]
}

resource "aws_ssoadmin_permission_set" "admin" {
  name             = "AdministratorAccess"
  description      = "Full admin — management account only, break-glass usage."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT1H"
}

resource "aws_ssoadmin_managed_policy_attachment" "admin" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.admin.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_ssoadmin_permission_set" "power_user" {
  name             = "PowerUserAccess"
  description      = "All AWS actions except IAM — for prod operators."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT4H"
}

resource "aws_ssoadmin_managed_policy_attachment" "power_user" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.power_user.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

resource "aws_ssoadmin_permission_set" "developer" {
  name             = "DeveloperAccess"
  description      = "EC2 + RDS + S3 + Lambda + CloudWatch — no IAM, no billing."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

# Inline policy — narrower than PowerUser, no IAM/billing.
data "aws_iam_policy_document" "developer" {
  statement {
    effect = "Allow"
    actions = [
      "ec2:*", "rds:*", "s3:*", "lambda:*", "cloudwatch:*",
      "logs:*", "dynamodb:*", "sqs:*", "sns:*", "kms:Describe*",
      "kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKey*",
      "secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret",
      "ssm:Get*", "ssm:List*", "ecr:Get*", "ecr:Describe*",
    ]
    resources = ["*"]
  }
  statement {
    effect = "Deny"
    actions = [
      "iam:*", "organizations:*", "controltower:*",
      "billing:*", "ce:*", "budgets:*", "aws-portal:*",
    ]
    resources = ["*"]
  }
}

resource "aws_ssoadmin_permission_set_inline_policy" "developer" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.developer.arn
  inline_policy      = data.aws_iam_policy_document.developer.json
}

resource "aws_ssoadmin_permission_set" "read_only" {
  name             = "ReadOnlyAccess"
  description      = "Read-only across all services. Finance, compliance, on-call observability."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "read_only" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.read_only.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_ssoadmin_permission_set" "security_audit" {
  name             = "SecurityAudit"
  description      = "Security team's audit access — read security configurations across services."
  instance_arn     = local.sso_instance_arn
  session_duration = "PT8H"
}

resource "aws_ssoadmin_managed_policy_attachment" "security_audit" {
  instance_arn       = local.sso_instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.security_audit.arn
  managed_policy_arn = "arn:aws:iam::aws:policy/SecurityAudit"
}
