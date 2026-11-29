#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

# ==========================================
# 1. Arguments
# ==========================================

MODE="${1:-}"

case "$MODE" in

  read-only)
    READ_ONLY=true
    ;;

  read-write)
    READ_ONLY=false
    ;;

  *)
    echo "Usage: $0 {read-only|read-write}"
    exit 1
    ;;

esac

# ==========================================
# 2. Project Configuration
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

TFVARS="$TF_DIR/application.auto.tfvars"

test -f "$TFVARS"

# ==========================================
# 3. Prevent Dual Writes
# ==========================================

# AWS 쓰기를 활성화할 때는 온프레미스가
# 반드시 Read-Only 상태여야 한다.

if [[ "$MODE" == "read-write" ]]
then

  SOURCE_MODE="$(
    docker compose exec -T app printenv READ_ONLY
  )"

  if [[ "$SOURCE_MODE" != "true" ]]
  then
    echo "[ERROR] Source must remain read-only"
    exit 1
  fi

  SOURCE_STATUS="$(
    curl -sS --max-time 20 \
      -o /dev/null \
      -w '%{http_code}' \
      -X POST \
      "${ONPREM_URL:-http://127.0.0.1:8080}/api/v1/orders" \
      -H 'Content-Type: application/json' \
      -d '{}'
  )"

  if [[ "$SOURCE_STATUS" != "503" ]]
  then
    echo "[ERROR] Source write freeze not verified"
    exit 1
  fi

fi

# ==========================================
# 4. Update Terraform Variables
# ==========================================

# 기존 이미지 태그, Task 개수, 허용 IP는 유지하고
# application_read_only 값만 변경한다.

python3 - "$TFVARS" "$READ_ONLY" <<'PY'
import os
import re
import sys
import tempfile

from pathlib import Path

path = Path(sys.argv[1])

value = sys.argv[2]

original = path.read_text()

updated, count = re.subn(
    r"(?m)^(\s*application_read_only\s*=\s*)(true|false)(\s*)$",
    lambda match: (
        match.group(1)
        + value
        + match.group(3)
    ),
    original
)

if count != 1:
    raise SystemExit(
        "Unexpected Terraform variable format"
    )

fd, temporary = tempfile.mkstemp(
    dir=path.parent
)

try:

    with os.fdopen(fd, "w") as file:
        file.write(updated)

    os.chmod(temporary, 0o600)

    os.replace(temporary, path)

finally:

    if os.path.exists(temporary):
        os.unlink(temporary)

print(f"application_read_only = {value}")
PY

# ==========================================
# 5. Terraform Plan
# ==========================================

terraform -chdir="$TF_DIR" fmt \
  application.auto.tfvars

terraform -chdir="$TF_DIR" validate

terraform -chdir="$TF_DIR" plan \
  -out=target-mode.tfplan

# ==========================================
# 6. Manual Approval
# ==========================================

echo
echo "Expected changes:"
echo "- Application ECS Task Definition revision"
echo "- Application ECS Service update"
echo
echo "Do not approve unrelated infrastructure changes."

read -r -p "Type APPLY to continue: " APPROVAL

if [[ "$APPROVAL" != "APPLY" ]]
then
  echo "Deployment cancelled."
  echo "Local tfvars was changed but AWS was not updated."
  exit 1
fi

terraform -chdir="$TF_DIR" apply \
  target-mode.tfplan

# ==========================================
# 7. Wait for Deployment
# ==========================================

CLUSTER="$(
  terraform -chdir="$TF_DIR" output -raw ecs_cluster_name
)"

SERVICE="$(
  terraform -chdir="$TF_DIR" output -raw application_service_name
)"

EXPECTED_TASK_DEFINITION="$(
  terraform -chdir="$TF_DIR" \
    output -raw application_task_definition_arn
)"

aws ecs wait services-stable \
  --cluster "$CLUSTER" \
  --services "$SERVICE"

# Circuit Breaker에 의해 이전 Revision으로
# Rollback된 상태를 성공으로 판단하지 않도록 검증

ACTUAL_TASK_DEFINITION="$(
  aws ecs describe-services \
    --cluster "$CLUSTER" \
    --services "$SERVICE" \
    --query 'services[0].taskDefinition' \
    --output text
)"

if [[ "$ACTUAL_TASK_DEFINITION" != "$EXPECTED_TASK_DEFINITION" ]]
then
  echo "[ERROR] Unexpected task definition"
  exit 1
fi

aws ecs describe-services \
  --cluster "$CLUSTER" \
  --services "$SERVICE" \
  --output json \
  | python3 -c '
import json
import sys

service = json.load(sys.stdin)["services"][0]

if not (
    service["desiredCount"] == 1
    and service["runningCount"] == 1
    and service["pendingCount"] == 0
    and len(service["deployments"]) == 1
    and service["deployments"][0].get("rolloutState")
        == "COMPLETED"
):
    raise SystemExit("Deployment validation failed")

print("[PASS] ECS deployment completed")
'

# ==========================================
# 8. Application Mode Validation
# ==========================================

APP_URL="$(
  terraform -chdir="$TF_DIR" output -raw application_url
)"

curl -fsS --max-time 20 \
  "$APP_URL/ready" > /dev/null

STATUS="$(
  curl -sS --max-time 20 \
    -o /dev/null \
    -w '%{http_code}' \
    -X POST "$APP_URL/api/v1/orders" \
    -H 'Content-Type: application/json' \
    -d '{}'
)"

if [[ "$MODE" == "read-only" ]]
then
  EXPECTED_STATUS=503
else
  # 쓰기 차단이 해제되면 빈 JSON은
  # 잘못된 요청이므로 HTTP 400을 반환해야 한다.
  EXPECTED_STATUS=400
fi

if [[ "$STATUS" != "$EXPECTED_STATUS" ]]
then
  echo "[ERROR] Unexpected HTTP status: $STATUS"
  exit 1
fi

echo "[PASS] Target mode verified: $MODE"

echo "TARGET_MODE_CHANGE_SUCCESS"
