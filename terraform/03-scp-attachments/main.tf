################################################################################
# 03-scp-attachments
#
# Reads every JSON file under ../../scps/<scope>/*.json and:
#   1. Creates an aws_organizations_policy resource per file (the SCP itself).
#   2. Attaches it to the appropriate target (org root, or specific OU).
#
# The directory under scps/ encodes the attachment scope:
#   scps/root/*               -> attached to org root
#   scps/all-ous/*            -> attached to every OU (Security, Infra, Workloads/*, Sandbox)
#   scps/security-ou/*        -> attached to Security OU only
#   scps/workloads-prod-ou/*  -> attached to Workloads/Production OU only
#
# Adding a new SCP: drop the JSON file in the right folder + update scps/README.md.
# Terraform discovers it automatically; no list edit here required.
################################################################################

locals {
  scp_dir = "${path.root}/../../scps"

  # Discover SCPs per scope. fileset() returns paths relative to its first arg.
  root_scps              = fileset(local.scp_dir, "root/*.json")
  all_ous_scps           = fileset(local.scp_dir, "all-ous/*.json")
  security_ou_scps       = fileset(local.scp_dir, "security-ou/*.json")
  workloads_prod_ou_scps = fileset(local.scp_dir, "workloads-prod-ou/*.json")

  # Friendly name = filename without extension, lowercased
  scp_name = { for f in concat(
    tolist(local.root_scps),
    tolist(local.all_ous_scps),
    tolist(local.security_ou_scps),
    tolist(local.workloads_prod_ou_scps),
    ) : f => replace(basename(f), ".json", "")
  }
}

# ── The SCP resources themselves ─────────────────────────────────────────────
# One aws_organizations_policy per JSON file across all scopes. The key in
# for_each is the scope-relative path (e.g. "root/deny-root-user-access.json"),
# so a rename or scope-move shows up as a clean replace in the plan.
resource "aws_organizations_policy" "scps" {
  for_each = toset(concat(
    tolist(local.root_scps),
    tolist(local.all_ous_scps),
    tolist(local.security_ou_scps),
    tolist(local.workloads_prod_ou_scps),
  ))

  name        = local.scp_name[each.key]
  description = "SCP managed by landing-zone repo (source: scps/${each.key})"
  type        = "SERVICE_CONTROL_POLICY"
  content     = file("${local.scp_dir}/${each.key}")
}

# ── Attach root-scope SCPs to the org root ───────────────────────────────────
resource "aws_organizations_policy_attachment" "root" {
  for_each  = local.root_scps
  policy_id = aws_organizations_policy.scps[each.value].id
  target_id = var.organization_root_id
}

# ── Attach "all-ous" SCPs to every OU below ──────────────────────────────────
# We attach to each OU individually (not at root) so the management account
# remains under fewer SCPs and break-glass operations stay possible.
resource "aws_organizations_policy_attachment" "all_ous" {
  for_each = {
    for pair in setproduct(tolist(local.all_ous_scps), keys(var.ou_ids)) :
    "${pair[0]}|${pair[1]}" => { scp = pair[0], ou = pair[1] }
  }
  policy_id = aws_organizations_policy.scps[each.value.scp].id
  target_id = var.ou_ids[each.value.ou]
}

# ── Security-OU SCPs ─────────────────────────────────────────────────────────
resource "aws_organizations_policy_attachment" "security_ou" {
  for_each  = local.security_ou_scps
  policy_id = aws_organizations_policy.scps[each.value].id
  target_id = var.ou_ids["security"]
}

# ── Workloads/Production OU SCPs ─────────────────────────────────────────────
resource "aws_organizations_policy_attachment" "workloads_prod_ou" {
  for_each  = local.workloads_prod_ou_scps
  policy_id = aws_organizations_policy.scps[each.value].id
  target_id = var.ou_ids["workloads_production"]
}
