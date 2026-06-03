output "scp_ids" {
  description = "Map of scope-relative SCP path -> Organisations policy ID. Used by drift-detection."
  value       = { for k, p in aws_organizations_policy.scps : k => p.id }
}

output "attachment_summary" {
  description = "Human-readable summary of which SCPs are attached where."
  value = {
    root_scps              = [for f in local.root_scps : local.scp_name[f]]
    all_ous_scps           = [for f in local.all_ous_scps : local.scp_name[f]]
    security_ou_scps       = [for f in local.security_ou_scps : local.scp_name[f]]
    workloads_prod_ou_scps = [for f in local.workloads_prod_ou_scps : local.scp_name[f]]
  }
}
