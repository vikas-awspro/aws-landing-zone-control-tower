#!/usr/bin/env python3
"""
validate_account_request.py — schema check for AFT account-request YAMLs.

Runs in PR gate via validate-account-request.yml. Catches malformed requests
BEFORE they reach the AFT pipeline, where the failure mode is opaque.

Usage:  python3 scripts/validate_account_request.py <file.yaml>
Exits 0 on pass, 1 on any validation failure.

Rules (matches aft-account-requests/README.md):
  - All required fields present.
  - account_name kebab-case, <=50 chars, matches [env]-[bu]-[app].
  - account_email is a valid-looking email.
  - environment in {prod, nonprod, sandbox}.
  - business_unit in APPROVED_BUS list.
  - OU path matches environment: prod -> Workloads/Production, etc.
  - cost_centre matches CC-NNNN.
  - budget_monthly_usd is a positive integer.
  - tags is a flat string->string map.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import yaml  # type: ignore

# Update both this list AND aft-account-requests/README.md when adding a BU.
APPROVED_BUS = {"fintech", "hr", "marketing", "data", "platform"}

REQUIRED_FIELDS = {
    "account_name", "account_email", "ou", "environment", "business_unit",
    "application", "cost_centre", "owner_email", "owner_slack",
    "budget_monthly_usd", "vpc_cidr_required", "tags",
}

ENV_OU_MAP = {
    "prod": "Workloads/Production",
    "nonprod": "Workloads/NonProduction",
    "sandbox": "Sandbox",
}

NAME_RE = re.compile(r"^(prod|nonprod|sandbox)-([a-z]+)-([a-z0-9-]+)$")
EMAIL_RE = re.compile(r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")
CC_RE = re.compile(r"^CC-\d{4}$")


def fail(msg: str) -> None:
    print(f"[FAIL] {msg}", file=sys.stderr)


def validate(path: Path) -> bool:
    try:
        doc = yaml.safe_load(path.read_text())
    except yaml.YAMLError as e:
        fail(f"invalid YAML: {e}")
        return False
    if not isinstance(doc, dict):
        fail("top-level must be a mapping")
        return False

    ok = True

    # Required fields
    missing = REQUIRED_FIELDS - doc.keys()
    if missing:
        fail(f"missing required fields: {', '.join(sorted(missing))}")
        ok = False

    # account_name
    name = doc.get("account_name", "")
    if len(name) > 50:
        fail(f"account_name too long ({len(name)} > 50)")
        ok = False
    m = NAME_RE.match(name)
    if not m:
        fail(f"account_name {name!r} does not match [env]-[bu]-[app]")
        ok = False
    else:
        env, bu, app = m.groups()

        if doc.get("environment") != env:
            fail(f"account_name prefix '{env}-' must match environment={doc.get('environment')}")
            ok = False
        if doc.get("business_unit") != bu:
            fail(f"account_name BU '{bu}' must match business_unit={doc.get('business_unit')}")
            ok = False
        if doc.get("application") != app:
            fail(f"account_name application '{app}' must match application={doc.get('application')}")
            ok = False

    # account_email
    if not EMAIL_RE.match(doc.get("account_email", "")):
        fail(f"account_email is not a valid email: {doc.get('account_email')!r}")
        ok = False

    # environment + OU consistency
    env = doc.get("environment")
    if env not in ENV_OU_MAP:
        fail(f"environment must be one of {sorted(ENV_OU_MAP)} (got {env!r})")
        ok = False
    elif doc.get("ou") != ENV_OU_MAP[env]:
        fail(f"environment={env} requires ou={ENV_OU_MAP[env]} (got {doc.get('ou')!r})")
        ok = False

    # business_unit
    if doc.get("business_unit") not in APPROVED_BUS:
        fail(f"business_unit {doc.get('business_unit')!r} not in approved list: {sorted(APPROVED_BUS)}")
        ok = False

    # cost_centre
    if not CC_RE.match(doc.get("cost_centre", "")):
        fail(f"cost_centre must match CC-NNNN (got {doc.get('cost_centre')!r})")
        ok = False

    # owner_email
    if not EMAIL_RE.match(doc.get("owner_email", "")):
        fail(f"owner_email is not a valid email: {doc.get('owner_email')!r}")
        ok = False

    # budget
    budget = doc.get("budget_monthly_usd")
    if not isinstance(budget, int) or budget <= 0:
        fail(f"budget_monthly_usd must be a positive integer (got {budget!r})")
        ok = False

    # tags
    tags = doc.get("tags", {})
    if not isinstance(tags, dict):
        fail("tags must be a mapping")
        ok = False
    elif not all(isinstance(k, str) and isinstance(v, (str, int)) for k, v in tags.items()):
        fail("all tag keys and values must be strings")
        ok = False

    if ok:
        print(f"[OK] {path.name}")
    return ok


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: validate_account_request.py <file.yaml> [...]", file=sys.stderr)
        return 1
    all_ok = True
    for arg in sys.argv[1:]:
        if not validate(Path(arg)):
            all_ok = False
    return 0 if all_ok else 1


if __name__ == "__main__":
    sys.exit(main())
