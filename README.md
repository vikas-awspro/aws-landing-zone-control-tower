# AWS Landing Zone — Control Tower + AFT

> Production landing zone for a 200+ workload cloud migration programme. AWS Control Tower as the governance plane, Account Factory for Terraform (AFT) as the vending mechanism, 11 Service Control Policies enforcing organisation-wide guardrails, centralised logging into a tamper-evident Log Archive, and a GitHub Actions CI/CD pipeline with OIDC — no long-lived AWS credentials anywhere.

![AWS](https://img.shields.io/badge/AWS-Control%20Tower%20%2B%20AFT-FF9900?logo=amazonaws&logoColor=white)
![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A51.6-7B42BC?logo=terraform&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/CI%2FCD-GitHub%20Actions%20%2B%20OIDC-2088FF?logo=githubactions&logoColor=white)
![Region](https://img.shields.io/badge/Home%20Region-ap--south--1-success)
![Status](https://img.shields.io/badge/Status-Production%20Ready-brightgreen)

---

## Architecture

![Landing Zone Architecture](docs/LZ_03_Architecture_Diagram.png)

The organisation runs on AWS Control Tower with a multi-OU structure that separates **security**, **infrastructure**, **workloads**, and **sandbox** accounts. AFT provisions accounts via pull request, SCPs enforce guardrails regardless of in-account IAM, the Log Archive account holds an immutable copy of every CloudTrail / Config / VPC Flow Log event, and a centralised egress VPC in the Network account routes all internet-bound traffic through AWS Network Firewall.

```
Root (Management account)
├── Security OU                           ← Created by Control Tower
│   ├── Log Archive account
│   └── Audit account                     (GuardDuty / Security Hub / Config delegated admin)
├── Infrastructure OU                     ← Custom OU
│   ├── Network account                   (TGW, IPAM, Network Firewall, Direct Connect)
│   ├── Shared Services account           (Route 53 Resolver, central VPC endpoints)
│   └── DevOps Tooling account            (CI/CD runners, ECR, Terraform state)
├── Workloads OU
│   ├── Production OU                     (per-app accounts: prod-fintech-payments, …)
│   └── NonProduction OU                  (per-app accounts: nonprod-fintech-payments, …)
└── Sandbox OU                            (developer accounts, 30-day TTL)
```

---

## What I designed vs. what I built

| What I designed (Requirements + Implementation Guide) | What I built (this repo) |
|---|---|
| AWS Organisations OU hierarchy with 4 top-level OUs + nested Production / NonProduction | `terraform/02-organisation-structure` — creates the OUs Control Tower doesn't create automatically |
| 11 mandatory SCPs across root and OU scopes (region lock, MFA-for-IAM, deny-IGW in Prod, deny-S3-public, etc.) | `scps/` — each SCP as a peer-reviewable JSON file + `terraform/03-scp-attachments` to attach them |
| AWS Control Tower in `ap-south-1`, governed regions `ap-south-1` + `ap-southeast-1`, IAM Identity Center as the only human access path | `DEPLOYMENT.md` Phase 1 — step-by-step CT setup; no Terraform (Control Tower is a managed service deployed via console / `aws controltower`) |
| Account Factory for Terraform (AFT) as the vending mechanism — every account starts from a YAML request, PR-reviewed, applied via pipeline | `terraform/04-aft-bootstrap` — deploys AFT in the management account; `aft-account-requests/` — example request files; `aft-account-customizations/` — 8 customisation modules applied to every new account |
| Centralised egress VPC + Transit Gateway + IPAM + Network Firewall in Network account; Route 53 Resolver + central VPC endpoints in Shared Services | `terraform/05-network-baseline` + `terraform/06-shared-services` |
| GitHub Actions CI/CD with OIDC, branch protection, PR plan / merge apply, daily drift detection, Slack notifications | `terraform/01-oidc-bootstrap` + `.github/workflows/` (5 workflows) + `scripts/drift_detection.py` |
| Per-account security baseline: CloudTrail, Config, GuardDuty, Security Hub, IAM Access Analyzer, S3 Block Public Access, EBS default encryption, IAM password policy, AWS Budget | `aft-account-customizations/` — one Terraform module per baseline check, runs automatically on every new account |

---

## Source documents

The Requirements Specification and Implementation Guide are the artifacts authored before any Terraform was written. They define the contract this repository delivers against.

| Document | Purpose |
|---|---|
| [`docs/LZ_01_Requirements_Specification.docx`](docs/LZ_01_Requirements_Specification.docx) | Technical requirements (CT, AFT, SCP, logging, networking, CI/CD, baseline) with acceptance criteria (AC-01 → AC-10) |
| [`docs/LZ_02_Implementation_Guide.docx`](docs/LZ_02_Implementation_Guide.docx) | Phased deployment sequence, OU hierarchy detail, SCP JSON examples, AFT account-request schema, GitHub Actions workflows, design decisions |
| [`docs/LZ_03_Architecture_Diagram.png`](docs/LZ_03_Architecture_Diagram.png) | Single-page architecture: accounts, OUs, network, logging, CI/CD all in one view |
| [`DEPLOYMENT.md`](DEPLOYMENT.md) | Step-by-step deployment runbook for the 5 phases (Foundation → Account Vending → Guardrails → Networking → CI/CD) |

---

## Why this approach (not the one in [`aws-landing-zone`](https://github.com/vikas-awspro/aws-landing-zone))

I have **two** landing-zone implementations in the portfolio. They're solving the same business problem with different architectural choices — knowing which one fits a given customer is itself the senior-architect deliverable.

| Concern | `aws-landing-zone` (custom Terraform) | `aws-landing-zone-control-tower` (this repo) |
|---|---|---|
| Governance plane | Roll-your-own: SCPs, OUs, baseline modules in Terraform | AWS Control Tower (managed service) + AFT |
| Account vending | `bootstrap/account_factory.sh` — bash + Terraform | AFT pipeline triggered by PR merge on YAML request file |
| Audit posture | Bespoke: this team owns every line | Inherits AWS-published baseline: CIS, NIST, AWS FSBP via Control Tower guardrails |
| Time to first account | ~25 minutes (manual factory script) | ~20 minutes (PR merge → pipeline) |
| Customisation ceiling | Unbounded (anything Terraform can express) | Constrained — must work within Control Tower's expected baseline |
| Right for | Customers with unusual requirements / existing org / need full control | Customers starting fresh + want AWS-supported managed foundation |
| Cost | ~$40–$300/month run-rate | Same range; Control Tower itself is free, billing is downstream services |

For this customer (greenfield migration of 200+ workloads, strong AWS partner relationship, audit requirements driven by CIS), **Control Tower + AFT is the right call** — it inherits AWS's published baseline and the team can build on top instead of maintaining the foundation.

---

## Key decisions

### 1. AFT over the Control Tower GUI Account Factory
AFT (Account Factory for Terraform) gives every account request a Git-reviewable YAML file, plan/apply lifecycle, drift detection, and state versioning. The GUI factory has none of those — accounts get created by clicks and you can't peer-review or audit who provisioned what. AFT is also where account *customisations* live (`aft-account-customizations/`), so the security baseline is consistently applied to every new account in the same code path.

### 2. GitHub Actions with OIDC, no stored credentials
The pipeline assumes a single management-account IAM role via OIDC token exchange. No `AWS_ACCESS_KEY_ID` ever sits in GitHub Secrets. Trust policy is scoped via `token.actions.githubusercontent.com:sub` to `repo:vikas-awspro/aws-landing-zone-control-tower:*` — only this repo can assume the role, only via GitHub-issued tokens. Rotation is automatic; revocation is one IAM-role-deletion away.

### 3. SCPs as JSON files, not inline Terraform
SCP JSON is the format AWS uses, the format auditors quote, the format AWS documentation examples are in. Storing them as standalone JSON (in `scps/`) means: every SCP is a 30-line peer-reviewable diff, the same files can be imported into `aws-organizations-test-policy` for what-if testing, and the validator scripts that compare deployed-vs-Git can do byte-level diffs without parsing Terraform. The attacher Terraform in `terraform/03-scp-attachments` just consumes them via `file()`.

### 4. Centralised egress + central VPC endpoints
Workload accounts in Prod OU cannot create Internet Gateways (SCP enforces). All egress flows through the Network account's egress VPC, through Network Firewall (DNS filtering, threat intel, protocol rules), out via NAT Gateways with stable Elastic IPs (for partner allowlisting). VPC interface endpoints for the 15 most-used AWS services live in Shared Services and are reachable from every workload VPC via TGW — saves ~$120/account/month in NAT data charges.

### 5. Two-account security delegation: Audit + Log Archive
The Management account is the highest-value target in the org — it stays minimal. GuardDuty, Security Hub, Config aggregator, and Macie are all **delegated** to the Audit account. CloudTrail / Config / VPC Flow Logs are written **write-only** to the Log Archive account, which is locked down with S3 Object Lock COMPLIANCE + bucket policy denies on delete from anyone except a break-glass role. Two control planes: detection (Audit), evidence (Log Archive). Neither workload accounts nor a compromised admin in one of them can tamper with the audit trail.

---

## Acceptance criteria coverage

Each AC from the TRS maps to a concrete artefact in this repo.

| AC | Requirement | Where it's delivered |
|---|---|---|
| AC-01 | AWS Organisations active, OU hierarchy matches §1.3 | [`terraform/02-organisation-structure/`](terraform/02-organisation-structure/) |
| AC-02 | Control Tower deployed in `ap-south-1`, Log Archive + Audit enrolled | [`DEPLOYMENT.md`](DEPLOYMENT.md) §2 — Control Tower setup |
| AC-03 | AFT pipeline deployed, test account vended end-to-end in <20 min | [`terraform/04-aft-bootstrap/`](terraform/04-aft-bootstrap/) + [`aft-account-requests/`](aft-account-requests/) |
| AC-04 | All 11 mandatory SCPs deployed, deny behaviour verified | [`scps/`](scps/) + [`terraform/03-scp-attachments/`](terraform/03-scp-attachments/) + [`scripts/verify_scps.py`](scripts/verify_scps.py) |
| AC-05 | CloudTrail flowing to Log Archive, Config aggregator in Audit account | [`aft-account-customizations/enable-cloudtrail-account/`](aft-account-customizations/enable-cloudtrail-account/) + Control Tower org trail |
| AC-06 | TGW deployed, IPAM allocating non-overlapping CIDRs, cross-VPC reachability | [`terraform/05-network-baseline/`](terraform/05-network-baseline/) |
| AC-07 | GitHub Actions OIDC, PR-plan / merge-apply, daily drift detection | [`terraform/01-oidc-bootstrap/`](terraform/01-oidc-bootstrap/) + [`.github/workflows/`](.github/workflows/) |
| AC-08 | New test account has GuardDuty / Config / CloudTrail / Security Hub <15 min after vending | [`aft-account-customizations/`](aft-account-customizations/) — runs automatically post-vending |
| AC-09 | AWS Budgets present in every account, alerts to FinOps | [`aft-account-customizations/create-budget/`](aft-account-customizations/create-budget/) |
| AC-10 | IAM Identity Center is the only human-access path; no IAM users with console access | [`aft-account-customizations/assign-permission-sets/`](aft-account-customizations/assign-permission-sets/) + SCP `deny-root-user-access` |

---

## Repository layout

```
aws-landing-zone-control-tower/
├── docs/                              ← Requirements, Implementation Guide, Architecture diagram
├── scps/                              ← 11 SCP JSON files, organised by attachment scope
│   ├── root/                          ← Attached to org root (applies everywhere)
│   ├── all-ous/                       ← Attached to every OU
│   ├── security-ou/                   ← Security OU only
│   └── workloads-prod-ou/             ← Workloads/Production OU only
├── terraform/
│   ├── 01-oidc-bootstrap/             ← GitHub Actions IAM OIDC provider + trust role
│   ├── 02-organisation-structure/      ← OUs Control Tower doesn't create (Infrastructure, Workloads/Prod, Workloads/NonProd)
│   ├── 03-scp-attachments/            ← Reads scps/*.json, attaches each to the right OU
│   ├── 04-aft-bootstrap/              ← AFT module — deploys the AFT pipeline in management
│   ├── 05-network-baseline/           ← TGW + IPAM + Network Firewall + centralised egress (Network account)
│   ├── 06-shared-services/            ← Route 53 Resolver + central VPC endpoints (Shared Services account)
│   └── modules/                       ← Reusable sub-modules
├── aft-account-customizations/        ← Terraform applied to every account post-vending
│   ├── delete-default-vpc/
│   ├── enable-cloudtrail-account/
│   ├── enable-guardduty-member/
│   ├── enable-security-hub-member/
│   ├── s3-account-baseline/
│   ├── ebs-default-encryption/
│   ├── create-budget/
│   └── assign-permission-sets/
├── aft-global-customizations/         ← Customisations applied org-wide (not per-account)
├── aft-account-requests/              ← Example YAML request files (one PR = one account)
├── scripts/                           ← scp_diff, verify_scps, drift_detection, validate_account_request
├── .github/workflows/                 ← scp-plan, scp-apply, drift-detection, pr-checks, validate-account-request
├── DEPLOYMENT.md                      ← Step-by-step deployment runbook
└── CHANGELOG.md
```

---

## Cost profile

| Item | Monthly cost | Notes |
|---|---|---|
| AWS Control Tower | **$0** | The service itself is free. |
| AFT pipeline (CodePipeline + Lambda + DynamoDB + S3) | ~$15 | Mostly DynamoDB on-demand for state. |
| CloudTrail org trail | ~$0–$5 | Free for the first management trail; data events add cost. |
| AWS Config (org-wide aggregator + recorder in every account) | ~$2/account × N | Largest steady-state cost at scale. |
| GuardDuty (all protection plans, all accounts) | ~$3/account × N | S3 / EKS / Malware scan / Lambda. |
| Security Hub (CIS + FSBP + PCI-DSS) | ~$1/account × N | |
| Transit Gateway | ~$36 + $0.02/GB | Per-attachment-hour + data processing. |
| Network Firewall | ~$400 | Endpoint per AZ. Heavy compared to a security group, but centralised. |
| NAT Gateways (egress VPC, 3 AZ) | ~$96 + data | One set serves all workload accounts. |
| Centralised VPC endpoints (Shared Services) | ~$110 | 15 endpoints × $7/month each. |
| **Steady state (5 accounts)** | **~$700/month** | Scales linearly with account count. |

Cost rationale: the central infra (TGW + Firewall + endpoints + NATs) is **shared** across all workload accounts — adding a 20th workload account adds only ~$6/account/month (CloudTrail + Config + GuardDuty + Security Hub baseline), not $250.

---

## Quick start

> Full walk-through in [DEPLOYMENT.md](DEPLOYMENT.md). Below is the 60-second overview.

<details>
<summary>5-phase deployment, ~10 days end-to-end</summary>

```bash
# Phase 1 — Foundation (Day 1)
# Manual: enable AWS Organisations, deploy Control Tower in ap-south-1 via console
# Then bootstrap GitHub Actions OIDC:
cd terraform/01-oidc-bootstrap
terraform init && terraform apply

# Phase 2 — Account Vending (Day 2–3)
# Deploy AFT in management account
cd ../04-aft-bootstrap
terraform init && terraform apply
# Open a PR with an account-request YAML; merge it; account is vended

# Phase 3 — Guardrails (Day 3–5)
# Build the OU hierarchy that Control Tower doesn't create automatically
cd ../02-organisation-structure
terraform init && terraform apply
# Attach the 11 SCPs (driven by scps/*.json)
cd ../03-scp-attachments
terraform init && terraform apply

# Phase 4 — Networking (Day 5–7)
# Network baseline in the Network account
cd ../05-network-baseline
terraform init && terraform apply
# Shared services in the Shared Services account
cd ../06-shared-services
terraform init && terraform apply

# Phase 5 — CI/CD (Day 7–10)
# Open a real account-request PR. The pipeline runs validate → plan → require approval → apply.
# All subsequent changes go through the same path.
```

</details>

---

## Author

**Vikas Jain** — Senior Cloud Architect, AWS ProServe Partner

Building AWS Landing Zones, Migration programmes, and Modernisation strategies for enterprise customers. This repo and its sibling [`aws-landing-zone`](https://github.com/vikas-awspro/aws-landing-zone) make up the **landing-zone pair** in my portfolio.

If you're evaluating Control Tower + AFT vs a custom Terraform foundation for your own programme, ping me — happy to talk through the trade-offs for your specific constraints.
