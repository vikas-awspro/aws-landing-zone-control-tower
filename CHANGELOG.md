# Changelog

All notable changes to this Landing Zone repo. Format loosely follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) — one section per
real deployment cut, not per PR.

## v1.0 — Initial Implementation

Foundation cut. Maps to TRS v1.0 and Implementation Guide v1.0 in [`docs/`](docs/).

### Added — Foundation
- `terraform/01-oidc-bootstrap/` — GitHub Actions OIDC provider + trust role
  scoped to this specific repo via the `sub` claim. No long-lived AWS credentials.
- `terraform/02-organisation-structure/` — custom OUs (Infrastructure,
  Workloads/Production, Workloads/NonProduction, Suspended) on top of the
  Control Tower-created Security + Sandbox OUs.

### Added — Account Vending
- `terraform/04-aft-bootstrap/` — Account Factory for Terraform deployed via
  the upstream AWS module. GitHub as VCS provider; OIDC-based authentication.
- `aft-account-requests/` — example request YAMLs + `_template.yaml`.
- `aft-account-customizations/` — 8 per-account customisation modules
  (delete-default-vpc, enable-cloudtrail-account, enable-guardduty-member,
  enable-security-hub-member, s3-account-baseline, ebs-default-encryption,
  create-budget, assign-permission-sets).
- `aft-global-customizations/` — org-wide delegation of GuardDuty / Security
  Hub / Access Analyzer admin to the Audit account; 5 IAM Identity Center
  permission sets.

### Added — Guardrails
- `scps/` — 11 SCP JSON files organised by attachment scope:
  - **Root**: `deny-root-user-access`, `deny-region-restriction`,
    `deny-leave-organisation`
  - **All OUs**: `deny-account-factory-bypass`, `deny-cloudtrail-modification`,
    `deny-guardduty-modification`, `deny-s3-public-access`, `require-mfa-for-iam`
  - **Security OU**: `deny-control-tower-modification`
  - **Workloads/Production OU**: `deny-internet-gateway-creation`,
    `deny-unencrypted-s3`
- `terraform/03-scp-attachments/` — `fileset()`-driven attacher. Drop a new
  JSON file in the right scope folder, Terraform discovers it.

### Added — Networking
- `terraform/05-network-baseline/` — VPC IPAM with four pools, Transit
  Gateway with three route tables (Prod / NonProd / Infra), centralised
  egress VPC with NAT Gateways in 3 AZs, AWS Network Firewall stateful
  policy. Shared org-wide via RAM.
- `terraform/06-shared-services/` — 15 central VPC interface endpoints,
  Route 53 Resolver inbound + outbound, on-prem DNS forwarding rule
  RAM-shared.

### Added — CI/CD
- `.github/workflows/scp-plan.yml` — PR trigger, posts plan to PR.
- `.github/workflows/scp-apply.yml` — merge trigger, GitHub Environments
  approval gate, post-apply verification, Slack notification.
- `.github/workflows/drift-detection.yml` — daily 02:00 UTC, opens an
  issue + Slack alert on any SCP / Control Tower / AFT drift.
- `.github/workflows/pr-checks.yml` — universal PR gate (fmt, tflint,
  tfsec, JSON validation, yamllint, shellcheck, ruff, markdown links).
- `.github/workflows/validate-account-request.yml` — YAML schema check on
  AFT account-request files.

### Added — Scripts
- `scripts/validate_scps.py` — JSON syntax + semantic + size validation.
- `scripts/scp_diff.py` — local vs deployed SCP diff for PR comments.
- `scripts/verify_scps.py` — post-apply verification.
- `scripts/drift_detection.py` — daily drift report.
- `scripts/validate_account_request.py` — AFT request YAML schema check.

### Documentation
- `README.md` — portfolio-grade summary with architecture, key decisions,
  AC coverage map, cost profile.
- `DEPLOYMENT.md` — 5-phase deployment runbook with troubleshooting.
- `docs/` — TRS + Implementation Guide + Architecture diagram source docs.
- `scps/README.md` — attachment matrix with per-OU policy counts.
- `aft-account-requests/README.md` — request flow + naming conventions.
- `aft-account-customizations/README.md` — list of customisations + add-new
  procedure.
