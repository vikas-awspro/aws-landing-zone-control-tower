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

provider "aws" {
  region = "ap-south-1"
  default_tags {
    tags = {
      ManagedBy  = "terraform"
      Repository = "aws-landing-zone-control-tower"
      Stage      = "02-organisation-structure"
    }
  }
}
