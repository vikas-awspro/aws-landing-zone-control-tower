################################################################################
# Customisation: enable-security-hub-member
#
# Enables Security Hub in the new account and accepts the org-admin invite
# from the Audit account. Subscribes to the CIS + FSBP standards (and
# PCI-DSS where the account is in scope per tags).
################################################################################

variable "aft_request" {
  type = any
}

resource "aws_securityhub_account" "main" {
  enable_default_standards = false # we subscribe explicitly to specific standards below
}

# ── CIS AWS Foundations Benchmark v2.0 ──────────────────────────────────────
resource "aws_securityhub_standards_subscription" "cis" {
  depends_on    = [aws_securityhub_account.main]
  standards_arn = "arn:aws:securityhub:${var.aft_request.aws_region}::standards/cis-aws-foundations-benchmark/v/2.0.0"
}

# ── AWS Foundational Security Best Practices ────────────────────────────────
resource "aws_securityhub_standards_subscription" "fsbp" {
  depends_on    = [aws_securityhub_account.main]
  standards_arn = "arn:aws:securityhub:${var.aft_request.aws_region}::standards/aws-foundational-security-best-practices/v/1.0.0"
}

# ── PCI-DSS v3.2.1 — only when the account is PCI-scoped via tag ────────────
resource "aws_securityhub_standards_subscription" "pci_dss" {
  count = lookup(var.aft_request.tags, "ComplianceScope", "") == "PCI-DSS" ? 1 : 0

  depends_on    = [aws_securityhub_account.main]
  standards_arn = "arn:aws:securityhub:${var.aft_request.aws_region}::standards/pci-dss/v/3.2.1"
}
