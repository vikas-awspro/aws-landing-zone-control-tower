variable "ct_management_account_id" {
  type        = string
  description = "AWS account ID of the Control Tower management account."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.ct_management_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "log_archive_account_id" {
  type        = string
  description = "AWS account ID of the Log Archive account (created by Control Tower)."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.log_archive_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "audit_account_id" {
  type        = string
  description = "AWS account ID of the Audit account (created by Control Tower)."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.audit_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "aft_management_account_id" {
  type        = string
  description = "AWS account ID hosting AFT itself. For most orgs this is the same as the CT management account."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aft_management_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "github_org" {
  type    = string
  default = "vikas-awspro"
}
