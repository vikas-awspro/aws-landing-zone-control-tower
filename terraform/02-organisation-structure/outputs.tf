output "organization_root_id" {
  value = local.root_id
}

# ou_ids is what stage 03-scp-attachments consumes. Required keys are
# enforced by the schema documented in scps/README.md.
output "ou_ids" {
  value = {
    security                = lookup(local.ct_managed_ous, "security", null)
    sandbox                 = lookup(local.ct_managed_ous, "sandbox", null)
    infrastructure          = aws_organizations_organizational_unit.infrastructure.id
    workloads               = aws_organizations_organizational_unit.workloads.id
    workloads_production    = aws_organizations_organizational_unit.workloads_production.id
    workloads_nonproduction = aws_organizations_organizational_unit.workloads_nonproduction.id
    suspended               = aws_organizations_organizational_unit.suspended.id
  }
}
