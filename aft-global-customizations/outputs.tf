# aft_globals — consumed by per-account customisations via AFT's
# global-injection mechanism. The per-account customisation modules see
# this as `var.aft_globals.<key>`.
output "permission_set_arns" {
  value = {
    AdministratorAccess = aws_ssoadmin_permission_set.admin.arn
    PowerUserAccess     = aws_ssoadmin_permission_set.power_user.arn
    DeveloperAccess     = aws_ssoadmin_permission_set.developer.arn
    ReadOnlyAccess      = aws_ssoadmin_permission_set.read_only.arn
    SecurityAudit       = aws_ssoadmin_permission_set.security_audit.arn
  }
}

output "identity_store_id" {
  value = local.identity_store_id
}

output "sso_instance_arn" {
  value = local.sso_instance_arn
}
