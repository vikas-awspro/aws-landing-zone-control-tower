# AFT Account Customisations

Terraform modules that AFT applies to **every account** after vending. AFT picks them up from this directory automatically — no per-account wiring needed.

## What runs in what order

AFT runs each customisation as a separate CodeBuild stage. Ordering is alphabetical, which is why each customisation directory has a numeric prefix in the larger-scale version of this pattern. For this implementation the customisations are independent (no cross-references), so order doesn't matter.

| Customisation | Purpose | Implements TRS req |
|---|---|---|
| [`delete-default-vpc/`](delete-default-vpc/) | Deletes the default VPC in every region | AC-08, baseline §default-VPC |
| [`enable-cloudtrail-account/`](enable-cloudtrail-account/) | Account-level CloudTrail trail (in addition to org trail) | LOG-01 |
| [`enable-guardduty-member/`](enable-guardduty-member/) | Accepts GuardDuty invitation from Audit account | LOG-06, AC-08 |
| [`enable-security-hub-member/`](enable-security-hub-member/) | Accepts Security Hub invitation, enables CIS + FSBP standards | LOG-05, AC-08 |
| [`s3-account-baseline/`](s3-account-baseline/) | Account-level S3 Block Public Access | baseline §S3 PAB |
| [`ebs-default-encryption/`](ebs-default-encryption/) | Region-wide EBS default encryption with CMK | baseline §EBS encryption |
| [`create-budget/`](create-budget/) | AWS Budget per account with 80/100% alerts | AF-05, AC-09 |
| [`assign-permission-sets/`](assign-permission-sets/) | IAM Identity Center permission sets, environment-driven | AC-10 |

## Input data

Each module receives the account request's YAML fields as Terraform input variables, plus AFT-injected context:

| Variable | Source | Example |
|---|---|---|
| `aft_request.account_id` | AFT runtime | `123456789012` |
| `aft_request.account_name` | YAML | `prod-fintech-payments` |
| `aft_request.environment` | YAML | `prod` / `nonprod` / `sandbox` |
| `aft_request.business_unit` | YAML | `fintech` |
| `aft_request.budget_monthly_usd` | YAML | `2000` |
| `aft_request.tags` | YAML | `{Project=...}` |
| `aft_globals.audit_account_id` | AFT bootstrap | `333333333333` |
| `aft_globals.log_archive_account_id` | AFT bootstrap | `222222222222` |
| `aft_globals.log_archive_bucket_name` | AFT bootstrap | `aws-controltower-logs-...` |

## Why one module per concern (not one big customisation)

- Each customisation has a single AWS service surface — easier to diff in a PR.
- A failure in one (e.g. budget creation fails because the account email isn't verified yet) doesn't block the rest from succeeding.
- New customisations can be added without touching existing ones.

## Adding a new customisation

1. Create a new directory: `aft-account-customizations/<your-customisation>/`
2. Put `main.tf`, `variables.tf`, optionally `providers.tf` (default provider configuration is auto-injected by AFT).
3. Update this README's table.
4. PR — `pr-checks.yml` validates `terraform fmt -check` and `terraform validate` on each customisation.
