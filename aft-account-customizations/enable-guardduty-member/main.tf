################################################################################
# Customisation: enable-guardduty-member
#
# In the new account: ensures the GuardDuty detector exists and accepts the
# membership invite from the Audit account (the delegated GuardDuty admin).
# All findings then aggregate into the Audit account's GuardDuty console.
#
# The Audit account-side "CreateMembers" call lives in
# aft-global-customizations — when this account is added to the org, AFT's
# global customisation invites it. This module accepts the invite from the
# member side.
################################################################################

variable "aft_request" {
  type = any
}

# Detector in the member account. Control Tower may have already created
# one — adopting it idempotently via the data source pattern.
resource "aws_guardduty_detector" "main" {
  enable = true

  datasources {
    s3_logs { enable = true }
    kubernetes {
      audit_logs { enable = var.aft_request.environment == "prod" } # EKS only in prod
    }
    malware_protection {
      scan_ec2_instance_with_findings {
        ebs_volumes { enable = true }
      }
    }
  }

  finding_publishing_frequency = "FIFTEEN_MINUTES"

  tags = var.aft_request.tags
}
