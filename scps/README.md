# Service Control Policies

Each SCP is a JSON file in the format AWS Organisations accepts directly. Files are grouped by attachment scope so the directory itself documents what gets attached where.

## Attachment matrix

| SCP file | Root | All OUs | Security OU | Workloads/Prod OU | Notes |
|---|:-:|:-:|:-:|:-:|---|
| [`root/deny-root-user-access.json`](root/deny-root-user-access.json) | ✓ | | | | Blocks every action when principal is root. |
| [`root/deny-region-restriction.json`](root/deny-region-restriction.json) | ✓ | | | | Allowed regions: `ap-south-1`, `ap-southeast-1`, `us-east-1`. Global services exempt via `NotAction`. |
| [`root/deny-leave-organisation.json`](root/deny-leave-organisation.json) | ✓ | | | | Prevents member-account removal. |
| [`all-ous/deny-account-factory-bypass.json`](all-ous/deny-account-factory-bypass.json) | | ✓ | | | Only Account Factory / AFT can `CreateAccount`. |
| [`all-ous/deny-cloudtrail-modification.json`](all-ous/deny-cloudtrail-modification.json) | | ✓ | | | CloudTrail cannot be stopped or deleted. |
| [`all-ous/deny-guardduty-modification.json`](all-ous/deny-guardduty-modification.json) | | ✓ | | | GuardDuty cannot be disabled at the workload level. |
| [`all-ous/deny-s3-public-access.json`](all-ous/deny-s3-public-access.json) | | ✓ | | | Account-level PAB cannot be disabled; public bucket ACLs blocked. |
| [`all-ous/require-mfa-for-iam.json`](all-ous/require-mfa-for-iam.json) | | ✓ | | | Destructive IAM actions require MFA. Automation roles exempt. |
| [`security-ou/deny-control-tower-modification.json`](security-ou/deny-control-tower-modification.json) | | | ✓ | | Log Archive + Audit accounts can't tamper with CT stacks. |
| [`workloads-prod-ou/deny-internet-gateway-creation.json`](workloads-prod-ou/deny-internet-gateway-creation.json) | | | | ✓ | Prod workload accounts route via centralised egress. |
| [`workloads-prod-ou/deny-unencrypted-s3.json`](workloads-prod-ou/deny-unencrypted-s3.json) | | | | ✓ | Every PutObject must specify SSE. |

## Per-OU policy count

Each OU is also subject to **inherited** SCPs from parent OUs and root.

| OU | Direct attachments | Inherited from root + all-ous | Total active |
|---|:-:|:-:|:-:|
| Root | 3 | n/a | 3 |
| Security OU | 1 | 3 (root) + 5 (all-ous) = 8 | 9 |
| Infrastructure OU | 0 | 8 | 8 |
| Workloads/Production OU | 2 | 8 | 10 |
| Workloads/NonProduction OU | 0 | 8 | 8 |
| Sandbox OU | 0 | 3 (root only — `all-ous` policies skip Sandbox by attaching at OU level, not org root) | 3 |

> AWS Organisations limit: **5 SCPs per attachment target**. The Workloads/Production OU is at 2 direct + 5 inherited from "all-ous"; the inherited ones are attached to the OU itself by Terraform stage `03-scp-attachments`, so each OU ends with at most 5 *direct* attachments. The "Inherited" count above is for clarity, not for the AWS limit.

## How attachment works

The `all-ous` policies are attached to each OU individually (not to the org root) because root-level policies are inherited by every account including the management account — and we want some flexibility for the management account.

Terraform in [`../terraform/03-scp-attachments/`](../terraform/03-scp-attachments/) reads each file with `file()` and creates `aws_organizations_policy` + `aws_organizations_policy_attachment` resources for each (file, target) pair.

## Adding a new SCP

1. Drop a new `.json` file in the appropriate scope folder (`root/`, `all-ous/`, etc.).
2. Update the attachment matrix above.
3. Open a PR — the `scp-plan.yml` workflow validates JSON syntax and shows the diff Terraform would apply.
4. Get one approving review (Cloud Architect or Security Lead).
5. Merge — `scp-apply.yml` deploys the SCP.

## Testing a new SCP before broad attachment

Use `aws organizations test-policy-association` (dry-run) to see what the new SCP would do to a specific account *before* attaching it for real:

```bash
aws organizations describe-policy --policy-id <new-policy-id> --query 'Policy.Content'
# Then in a Sandbox account, attempt the action the SCP should block.
# Confirm AccessDenied. Then attach to Production OU.
```
