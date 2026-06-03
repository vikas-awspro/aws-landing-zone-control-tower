# Deployment Guide — AWS Landing Zone (Control Tower + AFT)

Step-by-step runbook for the five deployment phases. Designed to be followed by a Cloud Engineer who has admin access to the management account but has not seen this repo before.

## Table of contents

1. [Prerequisites](#1-prerequisites)
2. [Phase 1 — Foundation (Day 1)](#2-phase-1--foundation-day-1)
3. [Phase 2 — Account Vending (Day 2–3)](#3-phase-2--account-vending-day-23)
4. [Phase 3 — Guardrails & Logging (Day 3–5)](#4-phase-3--guardrails--logging-day-35)
5. [Phase 4 — Networking Baseline (Day 5–7)](#5-phase-4--networking-baseline-day-57)
6. [Phase 5 — CI/CD Pipeline (Day 7–10)](#6-phase-5--cicd-pipeline-day-710)
7. [Post-deployment validation](#7-post-deployment-validation)
8. [Troubleshooting](#8-troubleshooting)

---

## 1. Prerequisites

### Local tools

| Tool | Minimum version | Why |
|---|---|---|
| AWS CLI v2 | 2.13+ | Console + scripted setup |
| Terraform | 1.6+ | Stage Terraform applies |
| `gh` (GitHub CLI) | 2.40+ | Repo + secrets bootstrap |
| `jq` | any | Pipeline scripts |
| Python | 3.10+ | Validators, drift-detection, request-validation |

### Accounts and emails

| Item | Notes |
|---|---|
| Management account | The AWS account that owns the Organisation. Has no workloads. |
| `log-archive@your-org.com` | Dedicated mailbox for the Log Archive account. Cannot be a personal email or alias. |
| `audit@your-org.com` | Dedicated mailbox for the Audit account. |
| `aws-<env>-<bu>-<app>@your-org.com` | One unique address per workload account. Gmail-style `+` aliases work in dev; do **not** use them for production. |

### Cross-checks before you start

```bash
# 1. AWS Organisations isn't already misconfigured in this account
aws organizations describe-organization --query 'Organization.MasterAccountId'
# Empty or NotFound → safe to deploy Control Tower fresh.
# Returns a different account ID → you're inside someone else's org. Stop.

# 2. Service-linked role for Control Tower can be created
aws iam list-policies --scope AWS \
  --query "Policies[?PolicyName=='AWSControlTowerServiceRolePolicy'].Arn" --output text

# 3. ap-south-1 service limits aren't exhausted
aws cloudtrail describe-trails --region ap-south-1 --query 'length(trailList)'
aws configservice describe-configuration-recorders --region ap-south-1

# 4. IAM Identity Center is in the right state (must be created in management region first if missing)
aws sso-admin list-instances --region ap-south-1
```

---

## 2. Phase 1 — Foundation (Day 1)

### 2.1. Deploy AWS Control Tower

Control Tower is deployed via the AWS console, not Terraform. It creates the Security OU, Log Archive account, Audit account, and the org trail.

1. Sign in to the **management account** as a user with `AdministratorAccess`.
2. Open **AWS Control Tower** → **Setup landing zone**.
3. Settings:
   - **Home region**: `ap-south-1`
   - **Additional governed region**: `ap-southeast-1`
   - **Log retention (S3)**: 365 days
   - **Log retention (CloudWatch)**: 90 days
   - **Log Archive account email**: `log-archive@your-org.com`
   - **Audit account email**: `audit@your-org.com`
4. Review and submit. Setup takes **~60 minutes**.
5. While it runs: open **IAM Identity Center** (also called AWS SSO) in `ap-south-1` and enable it. Choose either the built-in directory or external IdP (Okta / Azure AD via SAML).

### 2.2. Bootstrap GitHub Actions OIDC

The pipeline needs an IAM role in the management account that GitHub Actions can assume via OIDC. Create it before anything else, so every subsequent stage can be applied from CI.

```bash
cd terraform/01-oidc-bootstrap

terraform init

# REQUIRED: edit terraform.tfvars to set
#   github_org   = "vikas-awspro"
#   github_repo  = "aws-landing-zone-control-tower"
#   aws_region   = "ap-south-1"

terraform apply
```

Outputs include `github_actions_role_arn`. Add it to your repo's GitHub Secrets as `AWS_OIDC_ROLE_ARN`.

```bash
gh secret set AWS_OIDC_ROLE_ARN --body "$(terraform output -raw github_actions_role_arn)"
```

### 2.3. Build the extra OUs

Control Tower creates `Security` and `Sandbox` OUs. The Implementation Guide also requires `Infrastructure`, `Workloads/Production`, `Workloads/NonProduction`, and `Suspended` — these are built by stage 02.

```bash
cd ../02-organisation-structure
terraform init && terraform apply
```

---

## 3. Phase 2 — Account Vending (Day 2–3)

### 3.1. Deploy AFT in the management account

```bash
cd terraform/04-aft-bootstrap

# REQUIRED inputs in terraform.tfvars:
#   ct_management_account_id  = "111111111111"
#   log_archive_account_id    = "222222222222"
#   audit_account_id          = "333333333333"
#   aft_management_account_id = "111111111111"  # same as ct_management for small orgs

terraform init && terraform apply
```

AFT deploys its own CodePipeline + CodeBuild + Lambda + DynamoDB state machine in the management account. Apply takes ~25 minutes (AFT creates ~80 resources).

### 3.2. Provision the three Infrastructure accounts

Each one is one PR with an `aft-account-requests/*.yaml` file.

```bash
# Network account
cp aft-account-requests/_template.yaml aft-account-requests/network.yaml
# edit: account_name=network, ou=Infrastructure, environment=prod, …
git checkout -b account/network
git add aft-account-requests/network.yaml
git commit -m "Provision Network account"
gh pr create --title "Account: network"
# Request review → merge → AFT pipeline vends the account
```

Repeat for `shared-services` and `devops-tooling`.

After AFT completes (~20 min per account), confirm in **Control Tower → Accounts**: status should be **Enrolled**.

---

## 4. Phase 3 — Guardrails & Logging (Day 3–5)

### 4.1. Deploy and attach the SCPs

The SCPs live as JSON files in `scps/` so they're peer-reviewable in PRs. Terraform reads them via `file()` and attaches them to the right OUs.

```bash
cd terraform/03-scp-attachments
terraform init && terraform apply
```

The attacher logs which SCP got attached where — verify against `scps/README.md` table.

### 4.2. Verify the deny behaviour

```bash
python3 scripts/verify_scps.py
```

This script attempts a *small* set of representative actions that the SCPs should deny (e.g. `aws ec2 create-internet-gateway` from inside a Prod-OU account), and reports PASS/FAIL per SCP.

### 4.3. Centralised logging is mostly already done

Control Tower's setup created the org trail and Config delivery to Log Archive. What stage 02 / AFT adds on top:

- **Config aggregator** in Audit account (cross-account view) — deployed by AFT global customisations.
- **GuardDuty delegated admin** → Audit account — deployed by AFT global customisations.
- **Security Hub delegated admin** → Audit account — deployed by AFT global customisations.
- **Per-account CloudTrail** (in addition to org trail) — deployed by `aft-account-customizations/enable-cloudtrail-account/`.

---

## 5. Phase 4 — Networking Baseline (Day 5–7)

### 5.1. Deploy the Network account baseline

```bash
cd terraform/05-network-baseline

# Run *as the Network account* (provider's assume_role block does the cross-account hop).
# REQUIRED: terraform.tfvars sets the Network account ID and the org root ID.
terraform init && terraform apply
```

Builds:

- **VPC IPAM** (one pool per environment) in `ap-south-1`
- **Transit Gateway** with three route tables (Prod / NonProd / Infrastructure)
- **TGW RAM share** to the entire org
- **Centralised egress VPC** with NAT Gateways in 3 AZs
- **AWS Network Firewall** with stateful rules for DNS filtering + threat-intel block list

### 5.2. Deploy the Shared Services account baseline

```bash
cd ../06-shared-services
terraform init && terraform apply
```

Builds:

- **Route 53 Resolver** inbound + outbound endpoints
- **Forwarding rules** RAM-shared to all workload accounts
- **15 VPC Interface Endpoints** (ECR, SSM, Secrets Manager, KMS, …) RAM-shared

---

## 6. Phase 5 — CI/CD Pipeline (Day 7–10)

By this point most workflows are already running (you've been using them to apply earlier stages). The remaining steps are:

1. **Branch protection on `main`** — require 1 approving review, require `pr-checks` workflow to pass.
2. **Drift detection schedule** — `.github/workflows/drift-detection.yml` runs daily at 02:00 UTC.
3. **First real workload account** — open a PR with `aft-account-requests/prod-fintech-payments.yaml`. End-to-end timing target: PR open → account vended < 20 minutes.
4. **Slack notifications** — set `SLACK_WEBHOOK_URL` in repo secrets; workflows post on plan / apply / drift events.

---

## 7. Post-deployment validation

Run the full validation suite from any workstation with `AWS_OIDC_ROLE_ARN` set:

```bash
python3 scripts/verify_scps.py           # AC-04
python3 scripts/drift_detection.py       # AC-07 (drift sanity)
python3 scripts/validate_account_request.py aft-account-requests/_template.yaml  # AC-03
```

Manual checklist (one-line each):

- [ ] **AC-01** — `aws organizations list-organizational-units-for-parent --parent-id $(aws organizations list-roots --query 'Roots[0].Id' --output text)` returns Security, Infrastructure, Workloads, Sandbox.
- [ ] **AC-02** — Control Tower console shows Landing Zone version = latest, status = ACTIVE.
- [ ] **AC-05** — `aws s3 ls s3://aws-controltower-logs-…` shows recent CloudTrail / Config objects from every account.
- [ ] **AC-06** — `aws ec2 describe-transit-gateways` from a workload account shows the org-shared TGW.
- [ ] **AC-08** — Vend a new account via PR; within 15 min the account has Config / GuardDuty / Security Hub active.

---

## 8. Troubleshooting

### 8.1. Control Tower setup stuck in "PROCESSING" > 90 minutes

**Cause:** Likely a stale Config recorder or CloudTrail trail in `ap-south-1` from a previous attempt.

**Fix:**
```bash
aws configservice describe-configuration-recorders --region ap-south-1
aws cloudtrail describe-trails --region ap-south-1 --query 'trailList[*].Name'
# Delete any pre-existing recorder / trail not named "aws-controltower-*"
```

### 8.2. AFT pipeline fails: "no GitHub credentials configured"

**Cause:** AFT defaults to CodeCommit; you need to override to use GitHub.

**Fix:** in `terraform/04-aft-bootstrap/terraform.tfvars`, set `vcs_provider = "github"` and provide `github_token` from a PAT with `repo` scope. The PAT must be in Secrets Manager — never in Git.

### 8.3. SCP attachment fails: "InvalidInputException: more than 5 policies"

**Cause:** AWS Organisations has a hard limit of 5 SCPs per OU.

**Fix:** Merge SCPs that target similar actions into a single JSON file. The default 11 SCPs in this repo respect the limit (max 4 SCPs on any one OU), but if you've added custom ones, run `python3 scripts/check_scp_count.py`.

### 8.4. New AFT-vended account does not get GuardDuty enabled

**Cause:** GuardDuty `auto_enable_organization_members = "ALL"` only enables in *enrolled* members. Newly vended accounts need explicit `CreateMembers`. AFT customisation handles this — check the customisation pipeline logs.

**Fix:**
```bash
# In the Audit account
DET=$(aws guardduty list-detectors --query 'DetectorIds[0]' --output text)
aws guardduty create-members --detector-id "$DET" \
  --account-details "AccountId=<new-account-id>,Email=<account-email>"
```

### 8.5. Drift detection workflow flags an SCP as drifted, but nothing was changed in Git

**Cause:** AWS sometimes reformats SCP JSON (whitespace, key ordering). `scripts/drift_detection.py` compares semantically (parsed JSON), so the alert is real.

**Fix:** Inspect the diff. If it's a real change, revert via Terraform apply. If it's actually a no-op formatting drift, update the script's normalisation rules.
