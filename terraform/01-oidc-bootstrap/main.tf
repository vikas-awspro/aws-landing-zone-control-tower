################################################################################
# 01-oidc-bootstrap
#
# Bootstraps the GitHub Actions <-> AWS trust relationship in the management
# account. Output is `github_actions_role_arn` — set as the AWS_OIDC_ROLE_ARN
# GitHub repo secret; every subsequent workflow assumes it via OIDC.
#
# No long-lived AWS credentials exist anywhere in GitHub. The trust policy is
# scoped to this specific repo via the `sub` claim — only this repo's workflows
# can assume the role.
################################################################################

# ── GitHub OIDC provider in the management account ───────────────────────────
# AWS provides the well-known thumbprint for token.actions.githubusercontent.com.
# Rotation is handled by AWS; we don't need to refresh it.
resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]

  tags = {
    Purpose = "github-actions-oidc"
  }
}

# ── Trust policy: only this repo, only via GitHub-issued JWTs ────────────────
data "aws_iam_policy_document" "github_actions_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Scope to specific repo. Wildcard `:*` allows any branch / tag / environment
    # in the repo — tighten to `:ref:refs/heads/main` if you want main-only.
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_org}/${var.github_repo}:*"]
    }
  }
}

# ── The role the workflows assume ────────────────────────────────────────────
# Permissions are deliberately broad inside the management account because this
# role is what deploys SCPs, OU structure, AFT, and IAM Identity Center
# permission sets. We mitigate the blast radius by scoping the trust policy
# (above) — only this repo can assume it.
resource "aws_iam_role" "github_actions" {
  name                 = "${var.role_name_prefix}-LandingZoneRole"
  description          = "Assumed by GitHub Actions workflows in ${var.github_org}/${var.github_repo} via OIDC."
  assume_role_policy   = data.aws_iam_policy_document.github_actions_trust.json
  max_session_duration = 3600 # 1 hour — workflows complete well under this
}

# Broad permissions to manage SCPs, OUs, Control Tower, AFT bootstrap, IAM Identity Center.
# Tighten further once steady-state operations are understood.
resource "aws_iam_role_policy_attachment" "admin" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
