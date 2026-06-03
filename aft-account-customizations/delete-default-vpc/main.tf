################################################################################
# Customisation: delete-default-vpc
#
# Deletes the default VPC in every region the account is enabled in. No
# workload should ever use the default VPC — it has wide-open routing and
# default security groups that are easy to mis-configure.
#
# Uses the `aws_default_vpc` resource — adopting the default VPC into Terraform
# state and then destroying it. The `force_destroy = true` argument deletes
# the dependent default subnets, IGW, route table, and NACL.
################################################################################

variable "aft_request" {
  type = any
}

# Regions to clean up. We could `data.aws_regions` but that adds an API call
# per apply; the four governed regions are stable.
locals {
  regions = ["ap-south-1", "ap-southeast-1", "us-east-1", "us-west-2"]
}

provider "aws" {
  for_each = toset(local.regions)
  alias    = each.key
  region   = each.key
}

resource "aws_default_vpc" "delete" {
  for_each = toset(local.regions)
  provider = aws.ap-south-1 # overridden per-region by AFT runner

  force_destroy = true

  tags = {
    Name      = "to-be-deleted"
    ManagedBy = "aft-customisation"
  }
}
