terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 5.0" }
  }
  backend "s3" {
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Caller assumes the OrganizationAccountAccessRole in the Network account so
# this stage runs in that account context — the management account doesn't
# own these resources.
provider "aws" {
  region = "ap-south-1"
  assume_role {
    role_arn = "arn:aws:iam::${var.network_account_id}:role/OrganizationAccountAccessRole"
  }
  default_tags {
    tags = {
      ManagedBy  = "terraform"
      Repository = "aws-landing-zone-control-tower"
      Stage      = "05-network-baseline"
    }
  }
}
