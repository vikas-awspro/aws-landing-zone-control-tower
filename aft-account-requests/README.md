# AFT Account Requests

One YAML file = one AWS account. Open a PR with a new file (or modify an existing one) and the AFT pipeline vends the account on merge.

## How it works

```
1. Engineer opens PR with new YAML file in this directory
   ↓
2. .github/workflows/validate-account-request.yml runs:
     - JSON schema validation
     - Naming convention check (kebab-case, <50 chars)
     - OU exists
     - Email format
     - Budget is a positive integer
   ↓
3. Cloud Architect + Security Lead approve (2 reviewers required for Prod)
   ↓
4. PR merged to main
   ↓
5. AFT pipeline picks up the change → invokes Control Tower CreateAccount
   ↓
6. Control Tower enrols the account, deploys baseline StackSet
   ↓
7. AFT account-customizations pipeline runs (~5 min): VPC, budget, GuardDuty member, …
   ↓
8. Slack post in #landing-zone-changes — account ready
```

Target end-to-end: **< 20 minutes** from merge.

## Required fields

See [`_template.yaml`](_template.yaml). Every field marked "Required" is enforced by `scripts/validate_account_request.py`. Missing fields fail the PR check, not the apply.

## Naming convention

```
<environment>-<business-unit>-<application>
```

| Environment | Allowed | Example |
|---|---|---|
| `prod` | Workloads/Production OU only | `prod-fintech-payments` |
| `nonprod` | Workloads/NonProduction OU only | `nonprod-fintech-payments` |
| `sandbox` | Sandbox OU only | `sandbox-platform-team-a` |

The validator enforces consistency: a file in this directory named `prod-*` **must** have `ou: Workloads/Production` and `environment: prod`.

## Approved business units

Update both this list AND `scripts/validate_account_request.py` when adding a new BU.

- `fintech` — payments, core banking, lending
- `hr` — HR portal, payroll, time tracking
- `marketing` — campaigns, analytics, content
- `data` — data lake, ML platform, analytics workspace
- `platform` — shared infrastructure, internal tooling

## Decommissioning an account

Don't delete the YAML file. Instead, move the account to `Suspended` OU and add a `decommissioned: true` field:

```yaml
account_name: nonprod-hr-portal
ou: Suspended
decommissioned: true
decommissioned_on: '2026-08-15'
decommissioned_by: 'team-hr@your-org.com'
# … keep the rest of the fields for audit history
```

AFT detects the move-to-Suspended and disables IAM Identity Center assignments. The account itself is retained for 90 days (AWS billing reasons) before final closure.
