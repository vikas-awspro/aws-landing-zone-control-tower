variable "network_account_id" {
  type        = string
  description = "AWS account ID of the Network account (provisioned via AFT)."
  validation {
    condition     = can(regex("^[0-9]{12}$", var.network_account_id))
    error_message = "Must be a 12-digit AWS account ID."
  }
}
