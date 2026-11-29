#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# ==========================================
# 1. Configuration
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

REPORT_DIR="$ROOT_DIR/artifacts/rollback"

mkdir -p "$REPORT_DIR"

# ==========================================
# 2. Write Freeze Verification
# ==========================================

APP_URL="$(
  terraform -chdir="$TF_DIR" output -raw application_url
)"

for URL in \
  "${ONPREM_URL:-http://127.0.0.1:8080}" \
  "$APP_URL"
do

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
    echo "[ERROR] Both environments must be read-only"
    exit 1
  fi

done

# ==========================================
# 3. Terraform Outputs
# ==========================================

CLUSTER="$(
  terraform -chdir="$TF_DIR" output -raw ecs_cluster_name
)"

TASK_DEFINITION="$(
  terraform -chdir="$TF_DIR" \
    output -raw migration_task_definition_arn
)"

SUBNETS="$(
  terraform -chdir="$TF_DIR" \
    output -json public_subnet_ids
)"

SECURITY_GROUP="$(
  terraform -chdir="$TF_DIR" \
    output -raw migration_security_group_id
)"

TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"

EXPORT_KEY="rollback/orders-${TIMESTAMP}.dump"

# ==========================================
# 4. Network Configuration
# ==========================================

NETWORK="$(
  python3 - "$SUBNETS" "$SECURITY_GROUP" <<'PY'
import json
import sys

print(json.dumps({
    "awsvpcConfiguration": {
        "subnets": json.loads(sys.argv[1]),
        "securityGroups": [sys.argv[2]],
        "assignPublicIp": "ENABLED"
    }
}))
PY
)"

# ==========================================
# 5. Container Override
# ==========================================

OVERRIDES="$(
  python3 - "$EXPORT_KEY" <<'PY'
import json
import sys

print(json.dumps({
    "containerOverrides": [{
        "name": "migration",
        "command": ["/worker/export.py"],
        "environment": [{
            "name": "EXPORT_KEY",
            "value": sys.argv[1]
        }]
    }]
}))
PY
)"

# ==========================================
# 6. Execute Export Task
# ==========================================

aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$TASK_DEFINITION" \
  --launch-type FARGATE \
  --platform-version 1.4.0 \
  --count 1 \
  --network-configuration "$NETWORK" \
  --overrides "$OVERRIDES" \
  --output json \
  > "$REPORT_DIR/export-task.json"

TASK_ARN="$(
  python3 - "$REPORT_DIR/export-task.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as file:
    data = json.load(file)

if data.get("failures"):
    raise SystemExit(str(data["failures"]))

if len(data.get("tasks", [])) != 1:
    raise SystemExit("Unexpected task count")

print(data["tasks"][0]["taskArn"])
PY
)"

printf '%s\n' "$TASK_ARN" \
  > "$REPORT_DIR/export-task-arn.txt"

printf '%s\n' "$EXPORT_KEY" \
  > "$REPORT_DIR/export-key.txt"

echo "Export Task: $TASK_ARN"

# ==========================================
# 7. Wait and Verify
# ==========================================

aws ecs wait tasks-stopped \
  --cluster "$CLUSTER" \
  --tasks "$TASK_ARN"

EXIT_CODE="$(
  aws ecs describe-tasks \
    --cluster "$CLUSTER" \
    --tasks "$TASK_ARN" \
    --query 'tasks[0].containers[0].exitCode' \
    --output text
)"

if [[ "$EXIT_CODE" != "0" ]]
then

  aws ecs describe-tasks \
    --cluster "$CLUSTER" \
    --tasks "$TASK_ARN" \
    --query 'tasks[0].{
      Reason:stoppedReason,
      Containers:containers[].reason
    }'

  echo "[ERROR] Export task failed"

  exit 1

fi

echo "EXPORT_TASK_COMPLETED"
