################################################################################
# 02-organisation-structure
#
# Control Tower creates the Security OU and Sandbox OU automatically. This
# stage adds the OUs that the implementation guide requires but Control Tower
# does NOT create:
#   - Infrastructure OU
#   - Workloads OU (parent for nested Production / NonProduction OUs)
#   - Workloads/Production OU
#   - Workloads/NonProduction OU
#   - Suspended OU (quarantine for decommissioned accounts)
#
# Outputs the full ou_ids map used by stage 03-scp-attachments.
################################################################################

data "aws_organizations_organization" "current" {}

locals {
  root_id = data.aws_organizations_organization.current.roots[0].id
}

# ── Look up the OUs Control Tower already created ─────────────────────────────
data "aws_organizations_organizational_units" "root_children" {
  parent_id = local.root_id
}

locals {
  # Build a name->id map of the CT-created OUs by filtering known names.
  ct_managed_ous = {
    for ou in data.aws_organizations_organizational_units.root_children.children :
    lower(ou.name) => ou.id
    if contains(["Security", "Sandbox"], ou.name)
  }
}

# ── Custom OUs we create ─────────────────────────────────────────────────────
resource "aws_organizations_organizational_unit" "infrastructure" {
  name      = "Infrastructure"
  parent_id = local.root_id
}

resource "aws_organizations_organizational_unit" "workloads" {
  name      = "Workloads"
  parent_id = local.root_id
}

resource "aws_organizations_organizational_unit" "workloads_production" {
  name      = "Production"
  parent_id = aws_organizations_organizational_unit.workloads.id
}

resource "aws_organizations_organizational_unit" "workloads_nonproduction" {
  name      = "NonProduction"
  parent_id = aws_organizations_organizational_unit.workloads.id
}

resource "aws_organizations_organizational_unit" "suspended" {
  name      = "Suspended"
  parent_id = local.root_id
}
