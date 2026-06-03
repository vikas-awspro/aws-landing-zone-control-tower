################################################################################
# Customisation: s3-account-baseline
#
# Account-level S3 Block Public Access. Independent of any bucket-level
# setting — these flags force every bucket in the account to be private,
# even if a developer tries to PutBucketPublicAccessBlock with false.
#
# Combined with the SCP `deny-s3-public-access` (which prevents disabling
# the account-level PAB), this gives belt-and-braces protection against
# accidental S3 public exposure.
################################################################################

variable "aft_request" {
  type = any
}

resource "aws_s3_account_public_access_block" "main" {
  account_id              = var.aft_request.account_id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
