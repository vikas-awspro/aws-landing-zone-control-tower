################################################################################
# Customisation: enable-cloudtrail-account
#
# Creates an *account-level* CloudTrail trail, in addition to the
# organisation trail Control Tower creates centrally. Two reasons to have
# both:
#   1. Data events: the org trail captures management events only (it's
#      free for the first org trail). Data events (S3 object-level,
#      Lambda invoke) are per-account and have their own pricing.
#   2. Redundancy: if the org trail is misconfigured, the per-account
#      trail catches the gap. SCP `deny-cloudtrail-modification` protects
#      both from tampering.
################################################################################

variable "aft_request" {
  type = any
}

resource "aws_cloudtrail" "account" {
  name                          = "${var.aft_request.account_name}-account-trail"
  s3_bucket_name                = var.aft_globals.log_archive_bucket_name
  s3_key_prefix                 = "AWSLogs/${var.aft_request.account_id}/CloudTrail-account-trail"
  include_global_service_events = true
  is_multi_region_trail         = true
  enable_log_file_validation    = true
  kms_key_id                    = var.aft_globals.log_archive_kms_key_arn

  # Data events for Prod-OU accounts only — cost-conscious default.
  dynamic "event_selector" {
    for_each = var.aft_request.environment == "prod" ? [1] : []
    content {
      read_write_type           = "All"
      include_management_events = true

      data_resource {
        type   = "AWS::S3::Object"
        values = ["arn:aws:s3:::"]
      }
      data_resource {
        type   = "AWS::Lambda::Function"
        values = ["arn:aws:lambda"]
      }
    }
  }

  tags = var.aft_request.tags
}

variable "aft_globals" {
  type = any
}
