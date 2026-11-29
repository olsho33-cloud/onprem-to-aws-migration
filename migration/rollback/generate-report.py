import json

from datetime import datetime
from pathlib import Path


ROOT_DIR = Path(__file__).resolve().parents[2]

REPORT_DIR = ROOT_DIR / "artifacts/rollback"


def read_time(filename):

    return datetime.fromisoformat(
        (REPORT_DIR / filename)
        .read_text()
        .strip()
        .replace("Z", "+00:00")
    )


started = read_time("started-at.txt")

completed = read_time("completed-at.txt")

elapsed = (completed - started).total_seconds()

if elapsed < 0:
    raise SystemExit("Invalid recovery duration")

database_match = (
    (REPORT_DIR / "aws-frozen-db.txt").read_bytes()
    ==
    (REPORT_DIR / "recovered-db.txt").read_bytes()
)

api_report = json.loads(
    (
        REPORT_DIR
        / "recovered-api-validation.json"
    ).read_text()
)

api_pass = api_report["status"] == "PASS"

if not database_match or not api_pass:
    raise SystemExit("Rollback validation failed")

report = {
    "status": "PASS",
    "database_integrity": "PASS",
    "api_integration": "PASS",
    "observed_data_loss_records": 0,
    "recovery_elapsed_seconds": round(elapsed, 2),
    "recovery_elapsed_minutes": round(elapsed / 60, 2),
    "recovery_target_minutes": 15,
    "recovery_target_met": elapsed <= 900,
    "limitations": [
        "Planned recovery with accessible source data",
        "Manual validation time included",
        "No unplanned outage simulated",
        "No new order committed after local recovery",
        "No production traffic switching"
    ]
}

(REPORT_DIR / "rollback-report.json").write_text(
    json.dumps(report, indent=2) + "\n"
)

print(json.dumps(report, indent=2))

print("ROLLBACK_VALIDATION_PASSED")
