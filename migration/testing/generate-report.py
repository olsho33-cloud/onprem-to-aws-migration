#!/usr/bin/env python3

import json
import sys

from pathlib import Path
from datetime import datetime, timezone


ROOT_DIR = Path(__file__).resolve().parents[2]

REPORT_DIR = ROOT_DIR / "artifacts/integration"

BASELINE_DIR = ROOT_DIR / "artifacts/baseline"


def load(name):

    return json.loads(
        (REPORT_DIR / name).read_text()
    )


api = load("api-validation.json")

infra = load("infrastructure-validation.json")

db_match = (
    (BASELINE_DIR / "source-db.txt").read_bytes()
    ==
    (REPORT_DIR / "final-target-db.txt").read_bytes()
)

files_match = (
    (BASELINE_DIR / "source-files.sha256").read_bytes()
    ==
    (BASELINE_DIR / "target-files.sha256").read_bytes()
)

source_count = int(
    (BASELINE_DIR / "source-file-count.txt").read_text()
)

target_count = int(
    (BASELINE_DIR / "target-file-count.txt").read_text()
)

checks = {
    "API integration": api["status"] == "PASS",
    "Infrastructure validation": infra["status"] == "PASS",
    "Database integrity": db_match,
    "File integrity": files_match,
    "File count": source_count == target_count
}

ready = all(checks.values())

status = "GO" if ready else "NO-GO"

timestamp = datetime.now(timezone.utc).isoformat()

lines = [
    "# Migration Cutover Readiness Report",
    "",
    f"- Generated: {timestamp}",
    f"- Validation decision: **{status}**",
    "",
    "## Validation Summary",
    "",
    "| Check | Result |",
    "|---|---|"
]

for name, passed in checks.items():

    result = "PASS" if passed else "FAIL"

    lines.append(f"| {name} | {result} |")

lines.extend([
    "",
    "## File Migration",
    "",
    f"- Source files: {source_count}",
    f"- Target files: {target_count}",
    "",
    "## API Response Time",
    "",
    "| Endpoint | On-Prem Median (ms) | AWS Median (ms) |",
    "|---|---:|---:|"
])

for path, result in api.get("performance", {}).items():

    source = result["onprem"]["median_ms"]

    target = result["aws"]["median_ms"]

    lines.append(
        f"| {path} | {source} | {target} |"
    )

lines.extend([
    "",
    "## Cutover Conditions",
    "",
    "- Source writes must remain disabled.",
    "- Target writes must remain disabled until approval.",
    "- Final validation must be current.",
    "- Rollback procedure must be available.",
    "- No production traffic switch has been performed.",
    "",
    "## Limitations",
    "",
    "- Planned downtime migration.",
    "- No continuous data replication.",
    "- Single-task application deployment.",
    "- Single-AZ database and interface endpoints.",
    "- Sequential response time measurements only.",
    "- GO indicates technical validation, not production approval.",
    ""
])

report_path = REPORT_DIR / "cutover-readiness.md"

report_path.write_text(
    "\n".join(lines),
    encoding="utf-8"
)

print(f"Report: {report_path}")

print(f"CUTOVER_DECISION: {status}")

sys.exit(0 if ready else 1)
