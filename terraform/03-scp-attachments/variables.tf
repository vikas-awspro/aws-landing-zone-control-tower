variable "organization_root_id" {
  type        = string
  description = "AWS Organisations root id (r-xxxx)."

  validation {
    condition     = can(regex("^r-[a-z0-9]{4,32}$", var.organization_root_id))
    error_message = "organization_root_id must look like 'r-xxxx'. Get it via: aws organizations list-roots --query 'Roots[0].Id'."
  }
}

variable "ou_ids" {
  type        = map(string)
  description = <<-DOC
    Map of OU short name -> OU ID (ou-xxxx-yyyyyyyy). Required keys:
      security              -> Security OU id (created by Control Tower)
      infrastructure        -> Infrastructure OU id (custom)
      workloads_production  -> Workloads/Production OU id
      workloads_nonproduction -> Workloads/NonProduction OU id
      sandbox               -> Sandbox OU id (created by Control Tower)
    Output `ou_ids` from terraform/02-organisation-structure.
    DOC
}

variable "aws_region" {
  type        = string
  default     = "ap-south-1"
  description = "Region for the Terraform provider; Organisations is a global service, so this is effectively cosmetic."
}
