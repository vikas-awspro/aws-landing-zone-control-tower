################################################################################
# Customisation: assign-permission-sets
#
# Assigns IAM Identity Center permission sets to the new account based on the
# environment field of the account request. No long-lived IAM users with
# console access are created — all human access flows through Identity Center.
#
# Permission sets themselves are defined globally (in aft-global-customizations);
# this module just creates the per-account *assignments* mapping
# (permission_set, group) -> this account.
################################################################################

variable "aft_request" {
  type = any
}

variable "aft_globals" {
  type = any
  # Expected (subset):
  # {
  #   identity_store_id = "d-xxxxxxxxxx"
  #   permission_set_arns = {
  #     AdministratorAccess  = "arn:..."
  #     PowerUserAccess      = "arn:..."
  #     DeveloperAccess      = "arn:..."
  #     ReadOnlyAccess       = "arn:..."
  #     SecurityAudit        = "arn:..."
  #   }
  #   group_ids = {
  #     cloud-architects    = "..."
  #     security-team       = "..."
  #     <bu>-developers     = "..."
  #     <bu>-prod-operators = "..."
  #   }
  # }
}

locals {
  # The matrix of permission-sets to assign per environment.
  # Adjust here, not per-account — keeps the policy uniform.
  assignments = {
    prod = [
      { ps = "PowerUserAccess", group = "${var.aft_request.business_unit}-prod-operators" },
      { ps = "ReadOnlyAccess", group = "${var.aft_request.business_unit}-developers" },
      { ps = "SecurityAudit", group = "security-team" },
      { ps = "ReadOnlyAccess", group = "cloud-architects" },
    ]
    nonprod = [
      { ps = "DeveloperAccess", group = "${var.aft_request.business_unit}-developers" },
      { ps = "SecurityAudit", group = "security-team" },
      { ps = "ReadOnlyAccess", group = "cloud-architects" },
    ]
    sandbox = [
      { ps = "PowerUserAccess", group = "${var.aft_request.business_unit}-developers" },
      { ps = "SecurityAudit", group = "security-team" },
    ]
  }
}

resource "aws_ssoadmin_account_assignment" "main" {
  for_each = {
    for a in local.assignments[var.aft_request.environment] :
    "${a.ps}|${a.group}" => a
  }

  instance_arn       = "arn:aws:sso:::instance/${var.aft_globals.identity_store_id}"
  permission_set_arn = var.aft_globals.permission_set_arns[each.value.ps]
  principal_id       = var.aft_globals.group_ids[each.value.group]
  principal_type     = "GROUP"
  target_id          = var.aft_request.account_id
  target_type        = "AWS_ACCOUNT"
}
