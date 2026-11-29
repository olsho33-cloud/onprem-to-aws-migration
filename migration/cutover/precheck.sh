#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# ==========================================
# 1. Project Configuration
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

BASELINE_DIR="$ROOT_DIR/artifacts/baseline"

INTEGRATION_DIR="$ROOT_DIR/artifacts/integration"

CUTOVER_DIR="$ROOT_DIR/artifacts/cutover"

mkdir -p "$CUTOVER_DIR"

# [환경별 수정] 온프레미스 서비스 주소
ONPREM_URL="${ONPREM_URL:-http://127.0.0.1:8080}"

# Terraform Application Module의 ALB URL Output
APP_URL="$(
  terraform -chdir="$TF_DIR" output -raw application_url
)"

# ==========================================
# 2. Previous Validation Results
# ==========================================

python3 - "$INTEGRATION_DIR" <<'PY'
import json
import sys

from pathlib import Path

root = Path(sys.argv[1])

for filename in (
    "api-validation.json",
    "infrastructure-validation.json"
):

    data = json.loads(
        (root / filename).read_text()
    )

    if data.get("status") != "PASS":
        raise SystemExit(
            f"Validation failed: {filename}"
        )

    print(f"[PASS] {filename}")

report = (
    root / "cutover-readiness.md"
).read_text()

if "- Validation decision: **GO**" not in report:
    raise SystemExit("Cutover readiness is not GO")

print("[PASS] Previous cutover readiness GO")
PY

# ==========================================
# 3. Source Database Integrity
# ==========================================

# 기존 검증 기준을 보존한 후 현재 Source 재검증
TEMP_BASELINE="$(mktemp)"

trap 'rm -f "$TEMP_BASELINE"' EXIT

cp "$BASELINE_DIR/source-db.txt" "$TEMP_BASELINE"

./migration/testing/capture-source.sh

cmp "$TEMP_BASELINE" "$BASELINE_DIR/source-db.txt"

cmp \
  "$BASELINE_DIR/source-db.txt" \
  "$INTEGRATION_DIR/final-target-db.txt"

echo "[PASS] Source database unchanged"

# ==========================================
# 4. Source File Integrity
# ==========================================

(
  cd "$ROOT_DIR/onprem/files"

  sha256sum -c \
    "$BASELINE_DIR/source-files.sha256" \
    > /dev/null
)

./migration/testing/verify-files.sh

echo "[PASS] File integrity"

# ==========================================
# 5. Infrastructure Validation
# ==========================================

./migration/testing/verify-infrastructure.sh

# ==========================================
# 6. Application Readiness
# ==========================================

curl -fsS --max-time 20 \
  "$ONPREM_URL/ready" > /dev/null

curl -fsS --max-time 20 \
  "$APP_URL/ready" > /dev/null

echo "[PASS] Both applications ready"

# ==========================================
# 7. Source Write Freeze
# ==========================================

SOURCE_READ_ONLY="$(
  docker compose exec -T app printenv READ_ONLY
)"

if [[ "$SOURCE_READ_ONLY" != "true" ]]
then
  echo "[ERROR] Source writes are not frozen"
  exit 1
fi

echo "[PASS] Source write freeze"

# ==========================================
# 8. Target Write Freeze
# ==========================================

for URL in "$ONPREM_URL" "$APP_URL"
do

  # 빈 JSON을 사용하여 실수로 쓰기가 활성화되어
  # 있어도 정상 주문이 생성되지 않도록 함.

  STATUS="$(
    curl -sS --max-time 20 \
      -o /dev/null \
      -w '%{http_code}' \
      -X POST "$URL/api/v1/orders" \
      -H 'Content-Type: application/json' \
      -d '{}'
  )"

  if [[ "$STATUS" != "503" ]]
  then
    echo "[ERROR] Write freeze validation failed"
    exit 1
  fi

done

echo "[PASS] Both environments are read-only"

# ==========================================
# 9. Current Application Statistics
# ==========================================

curl -fsS --max-time 20 \
  "$ONPREM_URL/api/v1/stats" \
  > "$CUTOVER_DIR/source-before.json"

curl -fsS --max-time 20 \
  "$APP_URL/api/v1/stats" \
  > "$CUTOVER_DIR/target-before.json"

python3 - "$CUTOVER_DIR" <<'PY'
import json
import sys

from pathlib import Path

root = Path(sys.argv[1])

source = json.loads(
    (root / "source-before.json").read_text()
)

target = json.loads(
    (root / "target-before.json").read_text()
)

if source != target:
    raise SystemExit("Source and target statistics differ")

print("[PASS] Application statistics match")
PY

echo "CUTOVER_PRECHECK_PASSED"
