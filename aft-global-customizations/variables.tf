variable "audit_account_id" {
  type        = string
  description = "Audit account ID — receives delegated admin for GuardDuty, Security Hub, Access Analyzer."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.audit_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "log_archive_account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.log_archive_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}
