#!/usr/bin/env python3
"""
drift_detection.py — daily check that AWS state matches Git state.

Wraps scp_diff.py with machine-readable output for CI:
  - Writes a unified diff to the file given by --output.
  - Prefixes lines that represent drift with `DRIFT` (so the workflow can
    `grep -c '^DRIFT' /tmp/drift.txt` to count drift items).
  - Returns exit 0 if in-sync, exit 1 if drift detected (so the workflow
    can branch on the exit code as a backup signal).

Cleaner than parsing scp_diff.py's output in the workflow.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import boto3  # type: ignore

SCPS_DIR = Path(__file__).resolve().parents[1] / "scps"


def normalise(doc: dict) -> str:
    return json.dumps(doc, sort_keys=True, separators=(",", ":"))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="-", help="Output path (default: stdout)")
    args = parser.parse_args()

    out_lines: list[str] = []

    def emit(line: str) -> None:
        out_lines.append(line)

    client = boto3.client("organizations")

    # Local
    local = {f.stem: json.loads(f.read_text()) for f in SCPS_DIR.rglob("*.json")}
    # Deployed
    deployed: dict[str, dict] = {}
    for page in client.get_paginator("list_policies").paginate(Filter="SERVICE_CONTROL_POLICY"):
        for p in page["Policies"]:
            if p["AwsManaged"]:
                continue
            detail = client.describe_policy(PolicyId=p["Id"])["Policy"]
            deployed[detail["PolicySummary"]["Name"]] = json.loads(detail["Content"])

    drift_count = 0
    for name in sorted(set(local) | set(deployed)):
        if name in local and name not in deployed:
            emit(f"DRIFT MISSING_IN_AWS {name}")
            drift_count += 1
        elif name in deployed and name not in local:
            emit(f"DRIFT ORPHANED_IN_AWS {name}")
            drift_count += 1
        elif normalise(local[name]) != normalise(deployed[name]):
            emit(f"DRIFT CONTENT_DIVERGED {name}")
            emit(f"  Git:      {normalise(local[name])[:200]}…")
            emit(f"  AWS:      {normalise(deployed[name])[:200]}…")
            drift_count += 1
        else:
            emit(f"OK {name}")

    output = "\n".join(out_lines) + "\n"

    if args.output == "-":
        print(output, end="")
    else:
        Path(args.output).write_text(output)
        print(f"Wrote drift report to {args.output}", file=sys.stderr)

    print(f"\nSummary: {drift_count} drift item(s)", file=sys.stderr)
    return 1 if drift_count else 0


if __name__ == "__main__":
    sys.exit(main())
