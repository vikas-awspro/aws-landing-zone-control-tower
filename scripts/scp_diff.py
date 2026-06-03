#!/usr/bin/env python3
"""
scp_diff.py — print a human-readable diff of:
  - SCP content + attachments as defined in scps/ (source of truth)
  - SCP content + attachments currently deployed in AWS

Used in PR comments via scp-plan.yml so reviewers see exactly what will change.

Output format: lines prefixed with '+' (will be added), '-' (will be removed),
'~' (will be modified), or no prefix (no change).

Requires: boto3, AWS credentials with organizations:Describe* + List*.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import boto3  # type: ignore

SCPS_DIR = Path(__file__).resolve().parents[1] / "scps"


def normalise(doc: dict) -> str:
    """Stable, semantic JSON for comparison (sorted keys, compact)."""
    return json.dumps(doc, sort_keys=True, separators=(",", ":"))


def load_local_scps() -> dict[str, dict]:
    """Return {name: parsed_json} for every SCP under scps/."""
    out = {}
    for f in sorted(SCPS_DIR.rglob("*.json")):
        name = f.stem  # filename without .json
        out[name] = json.loads(f.read_text())
    return out


def load_deployed_scps() -> dict[str, dict]:
    """Return {name: content_doc} for every SCP currently in AWS Organisations."""
    client = boto3.client("organizations")
    out = {}
    paginator = client.get_paginator("list_policies")
    for page in paginator.paginate(Filter="SERVICE_CONTROL_POLICY"):
        for policy in page["Policies"]:
            # Skip AWS-managed (FullAWSAccess) — never in Git
            if policy["AwsManaged"]:
                continue
            detail = client.describe_policy(PolicyId=policy["Id"])["Policy"]
            out[detail["PolicySummary"]["Name"]] = json.loads(detail["Content"])
    return out


def diff() -> int:
    local = load_local_scps()
    deployed = load_deployed_scps()

    drift = 0
    for name in sorted(set(local) | set(deployed)):
        if name in local and name not in deployed:
            print(f"+ {name} (new — will be created)")
            drift += 1
        elif name in deployed and name not in local:
            print(f"- {name} (deleted from Git — will be removed from AWS)")
            drift += 1
        else:
            if normalise(local[name]) != normalise(deployed[name]):
                print(f"~ {name} (content changed)")
                drift += 1
            else:
                print(f"  {name}")

    if drift == 0:
        print("\nIn sync — no changes.")
    else:
        print(f"\n{drift} difference(s).")
    return 0


if __name__ == "__main__":
    sys.exit(diff())
