#!/usr/bin/env python3
"""
validate_scps.py — syntactic + semantic validation of every JSON file under scps/.

Catches issues before terraform plan runs (which would also fail, but with
worse error messages and a slower feedback loop).

Checks:
  1. File is valid JSON.
  2. Top-level has Version + Statement.
  3. Each statement has Effect (Allow/Deny), Action or NotAction, Resource.
  4. AWS Organisations limit: policy content <= 5120 bytes after minification.
  5. No accidental Allow statements (SCPs should generally be all-Deny).
  6. Condition keys are AWS-known (subset check — IAM has hundreds).

Exits 0 on success, 1 on any failure (CI-friendly).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

SCPS_DIR = Path(__file__).resolve().parents[1] / "scps"

# Known IAM condition keys we use. Add to this list when adopting new keys
# in new SCPs. Anything else triggers a warning (not a hard fail) because
# IAM has hundreds of keys and we don't want a static allow-list.
KNOWN_CONDITION_KEYS = {
    "aws:PrincipalArn", "aws:PrincipalAccount", "aws:PrincipalType",
    "aws:RequestedRegion", "aws:MultiFactorAuthPresent",
    "aws:SourceAccount", "aws:SourceOrgID", "aws:SourceArn",
    "s3:x-amz-acl", "s3:x-amz-server-side-encryption",
    "s3:PublicAccessBlockEnabled",
}

MAX_POLICY_BYTES = 5120


def fail(path: Path, msg: str) -> None:
    print(f"[FAIL] {path.relative_to(SCPS_DIR.parent)}: {msg}", file=sys.stderr)


def warn(path: Path, msg: str) -> None:
    print(f"[WARN] {path.relative_to(SCPS_DIR.parent)}: {msg}")


def validate_file(path: Path) -> bool:
    try:
        raw = path.read_text()
    except OSError as e:
        fail(path, f"could not read: {e}")
        return False

    try:
        doc = json.loads(raw)
    except json.JSONDecodeError as e:
        fail(path, f"invalid JSON: {e}")
        return False

    ok = True

    # Top-level shape
    if doc.get("Version") != "2012-10-17":
        fail(path, "Version must be '2012-10-17'")
        ok = False
    statements = doc.get("Statement")
    if not statements:
        fail(path, "missing or empty Statement")
        return False
    if not isinstance(statements, list):
        statements = [statements]

    # Per-statement shape
    for i, stmt in enumerate(statements):
        if not isinstance(stmt, dict):
            fail(path, f"Statement[{i}] is not an object")
            ok = False
            continue
        if stmt.get("Effect") not in ("Allow", "Deny"):
            fail(path, f"Statement[{i}] Effect must be Allow or Deny (got {stmt.get('Effect')!r})")
            ok = False
        if "Action" not in stmt and "NotAction" not in stmt:
            fail(path, f"Statement[{i}] requires Action or NotAction")
            ok = False
        if "Resource" not in stmt and "NotResource" not in stmt:
            fail(path, f"Statement[{i}] requires Resource or NotResource")
            ok = False

        # Warn on Allow — SCPs are normally all-Deny because IAM is allow-by-default
        # and SCP Allows can be confusing alongside permission-boundary semantics.
        if stmt.get("Effect") == "Allow":
            warn(path, f"Statement[{i}] uses Allow — SCPs typically use only Deny")

        # Condition-key sanity
        cond = stmt.get("Condition") or {}
        for _op, kv in cond.items():
            if not isinstance(kv, dict):
                continue
            for key in kv:
                if key not in KNOWN_CONDITION_KEYS:
                    warn(path, f"Statement[{i}] uses unknown condition key {key!r} (allowed but flagged)")

    # AWS Organisations size limit (after minification)
    minified = json.dumps(doc, separators=(",", ":"))
    size = len(minified.encode())
    if size > MAX_POLICY_BYTES:
        fail(path, f"policy is {size} bytes minified; AWS limit is {MAX_POLICY_BYTES}")
        ok = False

    if ok:
        print(f"[OK]   {path.relative_to(SCPS_DIR.parent)} ({size}/{MAX_POLICY_BYTES} bytes)")
    return ok


def main() -> int:
    all_ok = True
    files = sorted(SCPS_DIR.rglob("*.json"))
    if not files:
        print(f"No SCP files found under {SCPS_DIR}", file=sys.stderr)
        return 1
    for f in files:
        if not validate_file(f):
            all_ok = False
    if not all_ok:
        print("\nValidation FAILED. Fix the issues above and re-run.", file=sys.stderr)
        return 1
    print(f"\nValidation OK ({len(files)} files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
