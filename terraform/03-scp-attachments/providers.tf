terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 5.0" }
  }

  # Partial backend — supply bucket + key at `terraform init -backend-config=...`
  # so the same code applies to any management account.
  backend "s3" {
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true # S3-native state locking, Terraform >= 1.10
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      ManagedBy  = "terraform"
      Repository = "aws-landing-zone-control-tower"
      Stage      = "03-scp-attachments"
    }
  }
}
