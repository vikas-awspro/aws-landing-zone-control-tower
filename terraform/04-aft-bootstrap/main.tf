################################################################################
# 04-aft-bootstrap
#
# Deploys AFT (Account Factory for Terraform) in the management account.
# AFT is a published AWS Terraform module that builds CodePipeline +
# CodeBuild + Lambda + DynamoDB + S3 to vend accounts via Git pull requests.
#
# After this stage:
#   - A `aft-management-*` IAM role exists in the management account
#   - The AFT pipeline is wired to the four Git repositories below
#   - Opening a PR with an account-request YAML triggers account creation
#
# Source: https://github.com/aws-ia/terraform-aws-control_tower_account_factory
# Module docs: https://docs.aws.amazon.com/controltower/latest/userguide/aft-overview.html
################################################################################

module "aft" {
  source  = "aws-ia/control_tower_account_factory/aws"
  version = "~> 1.13"

  # ── Account IDs (from Control Tower setup output) ───────────────────────────
  ct_management_account_id  = var.ct_management_account_id
  log_archive_account_id    = var.log_archive_account_id
  audit_account_id          = var.audit_account_id
  aft_management_account_id = var.aft_management_account_id

  # ── Regions ─────────────────────────────────────────────────────────────────
  ct_home_region              = "ap-south-1"
  tf_backend_secondary_region = "ap-southeast-1"

  # ── VCS provider — GitHub (default is CodeCommit) ──────────────────────────
  vcs_provider          = "github"
  github_enterprise_url = "" # leave blank for github.com

  # AFT clones from these four repos. Their structure is fixed by AFT — see
  # https://docs.aws.amazon.com/controltower/latest/userguide/aft-architecture.html
  account_request_repo_name                       = "${var.github_org}/aws-landing-zone-control-tower-account-requests"
  account_request_repo_branch                     = "main"
  global_customizations_repo_name                 = "${var.github_org}/aws-landing-zone-control-tower" # this repo
  global_customizations_repo_branch               = "main"
  account_customizations_repo_name                = "${var.github_org}/aws-landing-zone-control-tower" # this repo
  account_customizations_repo_branch              = "main"
  account_provisioning_customizations_repo_name   = "${var.github_org}/aws-landing-zone-control-tower"
  account_provisioning_customizations_repo_branch = "main"

  # ── Feature toggles ─────────────────────────────────────────────────────────
  aft_metrics_reporting                   = false # opt out of AWS-collected metrics
  aft_feature_cloudtrail_data_events      = true
  aft_feature_enterprise_support          = false
  aft_feature_delete_default_vpcs_enabled = true

  # ── Maintenance window for AFT itself ───────────────────────────────────────
  cloudwatch_log_group_retention = "90"

  tags = {
    Project   = "aws-landing-zone-control-tower"
    ManagedBy = "terraform"
  }
}
