terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 5.0" }
  }

  # OIDC bootstrap typically runs from a local laptop on day 0 — state lives
  # in S3 from the first apply onwards. Comment out the backend block on the
  # very first run if you don't yet have a state bucket.
  backend "s3" {
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      ManagedBy  = "terraform"
      Repository = "aws-landing-zone-control-tower"
      Stage      = "01-oidc-bootstrap"
    }
  }
}
