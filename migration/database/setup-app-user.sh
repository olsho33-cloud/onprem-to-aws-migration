#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# ==========================================
# 1. 프로젝트 경로
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

# ==========================================
# 2. Terraform Output 참조
# ==========================================

CLUSTER="$(
  terraform -chdir="$TF_DIR" output -raw ecs_cluster_name
)"

TASK_DEFINITION="$(
  terraform -chdir="$TF_DIR" output -raw migration_task_definition_arn
)"

MIGRATION_SG="$(
  terraform -chdir="$TF_DIR" output -raw migration_security_group_id
)"

PUBLIC_SUBNETS="$(
  terraform -chdir="$TF_DIR" output -json public_subnet_ids
)"

# application-secret.tf에서 생성한 Secret ARN
APP_SECRET_ARN="$(
  terraform -chdir="$TF_DIR" output -raw application_db_secret_arn
)"

LOG_GROUP="$(
  terraform -chdir="$TF_DIR" output -raw migration_log_group_name
)"

# ==========================================
# 3. Network Configuration
# ==========================================

NETWORK_CONFIG="$(
  python3 - "$PUBLIC_SUBNETS" "$MIGRATION_SG" <<'PY'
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
# 4. Container Override
# ==========================================

OVERRIDES="$(
  python3 - "$APP_SECRET_ARN" <<'PY'
import json
import sys

print(json.dumps({
    "containerOverrides": [
        {
            "name": "migration",
            "command": [
                "/worker/setup_app_user.py"
            ],
            "environment": [
                {
                    "name": "APP_DB_SECRET_ARN",
                    "value": sys.argv[1]
                }
            ]
        }
    ]
}))
PY
)"

# ==========================================
# 5. ECS Task 실행
# ==========================================

mkdir -p artifacts/migration

RESULT_FILE="$(
  mktemp artifacts/migration/setup-app-user-XXXXXX.json
)"

aws ecs run-task \
  --cluster "$CLUSTER" \
  --task-definition "$TASK_DEFINITION" \
  --launch-type FARGATE \
  --platform-version "1.4.0" \
  --count 1 \
  --network-configuration "$NETWORK_CONFIG" \
  --overrides "$OVERRIDES" \
  --output json > "$RESULT_FILE"

# ==========================================
# 6. RunTask 결과 검증
# ==========================================

TASK_ARN="$(
  python3 - "$RESULT_FILE" <<'PY'
import json
import sys

with open(sys.argv[1]) as f:
    result = json.load(f)

if result.get("failures"):
    print(result["failures"], file=sys.stderr)
    sys.exit(1)

tasks = result.get("tasks", [])

if len(tasks) != 1:
    sys.exit("Expected exactly one task")

print(tasks[0]["taskArn"])
PY
)"

printf '%s\n' "$TASK_ARN" \
  > artifacts/migration/setup-app-user-task-arn.txt

TASK_ID="${TASK_ARN##*/}"

echo "[INFO] Task submitted: $TASK_ARN"

# ==========================================
# 7. Task 종료 대기
# ==========================================

aws ecs wait tasks-stopped \
  --cluster "$CLUSTER" \
  --tasks "$TASK_ARN"

# ==========================================
# 8. 종료 코드 확인
# ==========================================

EXIT_CODE="$(
  aws ecs describe-tasks \
    --cluster "$CLUSTER" \
    --tasks "$TASK_ARN" \
    --query 'tasks[0].containers[0].exitCode' \
    --output text
)"

echo "[INFO] Exit code: $EXIT_CODE"

if [[ "$EXIT_CODE" != "0" ]]
then

  aws ecs describe-tasks \
    --cluster "$CLUSTER" \
    --tasks "$TASK_ARN" \
    --query 'tasks[0].{
      StopCode:stopCode,
      StoppedReason:stoppedReason,
      Containers:containers[].{
        ExitCode:exitCode,
        Reason:reason
      }
    }' \
    --output json

  echo "[ERROR] Application DB configuration failed"

  exit 1
fi

echo "[SUCCESS] Application DB configuration task completed"

echo "Log group: $LOG_GROUP"

echo "Log stream: worker/migration/$TASK_ID"
