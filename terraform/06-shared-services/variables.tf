variable "shared_services_account_id" {
  type        = string
  description = "AWS account ID of the Shared Services account."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.shared_services_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}

variable "transit_gateway_id" {
  type        = string
  description = "TGW ID from stage 05-network-baseline output `transit_gateway_id`."
}

variable "infrastructure_ipam_pool_id" {
  type        = string
  description = "IPAM pool ID for Infrastructure VPCs from stage 05-network-baseline."
}
