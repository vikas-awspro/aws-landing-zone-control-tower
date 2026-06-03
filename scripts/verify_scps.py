#!/usr/bin/env python3
"""
verify_scps.py — post-apply verification.

After `terraform apply` for stage 03-scp-attachments, confirm that:
  1. Every JSON file under scps/ has a corresponding SCP in AWS.
  2. Every SCP is attached to at least one target (root / OU).
  3. The deployed content matches the local content byte-for-byte
     (after canonical-JSON normalisation).

Run from scp-apply.yml after terraform finishes. Exits non-zero if any
inconsistency is found — fails the workflow loudly so we don't merge a
'green' apply that didn't actually do what the PR claimed.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import boto3  # type: ignore

SCPS_DIR = Path(__file__).resolve().parents[1] / "scps"


def normalise(doc: dict) -> str:
    return json.dumps(doc, sort_keys=True, separators=(",", ":"))


def main() -> int:
    client = boto3.client("organizations")

    # Build local map (name -> file)
    local_files = {f.stem: f for f in SCPS_DIR.rglob("*.json")}

    # Build deployed map (name -> {id, content})
    deployed: dict[str, dict] = {}
    for page in client.get_paginator("list_policies").paginate(Filter="SERVICE_CONTROL_POLICY"):
        for p in page["Policies"]:
            if p["AwsManaged"]:
                continue
            detail = client.describe_policy(PolicyId=p["Id"])["Policy"]
            deployed[detail["PolicySummary"]["Name"]] = {
                "id": p["Id"],
                "content": json.loads(detail["Content"]),
            }

    errors = []

    for name, path in local_files.items():
        if name not in deployed:
            errors.append(f"{name}: present in Git but NOT deployed (run apply?)")
            continue
        local_content = json.loads(path.read_text())
        if normalise(local_content) != normalise(deployed[name]["content"]):
            errors.append(f"{name}: deployed content differs from Git")
            continue
        targets = client.list_targets_for_policy(PolicyId=deployed[name]["id"])["Targets"]
        if not targets:
            errors.append(f"{name}: deployed but not attached to any target")
            continue
        print(f"[OK] {name} -> {len(targets)} attachment(s)")

    for name in deployed:
        if name not in local_files:
            errors.append(f"{name}: deployed but NOT in Git (orphan — should be removed or re-imported)")

    if errors:
        print("\nVerification FAILED:", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        return 1
    print(f"\nVerification OK ({len(local_files)} SCPs)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
