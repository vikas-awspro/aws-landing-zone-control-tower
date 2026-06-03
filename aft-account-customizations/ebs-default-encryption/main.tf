################################################################################
# Customisation: ebs-default-encryption
#
# Enables EBS default encryption at the region level for every governed
# region the account is enabled in. Once on, ANY new EBS volume in the
# region is auto-encrypted with the account's default KMS key — no way to
# create an unencrypted volume.
#
# Note: this is per-region — must be applied via a per-region provider
# alias to cover all governed regions.
################################################################################

variable "aft_request" {
  type = any
}

# ── Region providers ─────────────────────────────────────────────────────────
# AFT injects the default `aws` provider; we add explicit aliases for the
# additional governed regions.

resource "aws_ebs_encryption_by_default" "ap_south_1" {
  enabled = true
  # Default provider is ap-south-1 — no alias needed
}

provider "aws" {
  alias  = "ap_southeast_1"
  region = "ap-southeast-1"
}

resource "aws_ebs_encryption_by_default" "ap_southeast_1" {
  provider = aws.ap_southeast_1
  enabled  = true
}

provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

resource "aws_ebs_encryption_by_default" "us_east_1" {
  provider = aws.us_east_1
  enabled  = true
}
