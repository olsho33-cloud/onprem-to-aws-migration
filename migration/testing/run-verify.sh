#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

# Terraform Output 참조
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

# Dockerfile의 기본 CMD를 verify.py로 변경
OVERRIDES='{
  "containerOverrides": [
    {
      "name": "migration",
      "command": ["/worker/verify.py"]
    }
  ]
}'

mkdir -p artifacts/migration

RESULT_FILE="$(mktemp artifacts/migration/verify-task-XXXXXX.json)"

aws ecs run-task \
    --cluster "$CLUSTER" \
    --task-definition "$TASK_DEFINITION" \
    --launch-type FARGATE \
    --platform-version "1.4.0" \
    --count 1 \
    --network-configuration "$NETWORK_CONFIG" \
    --overrides "$OVERRIDES" \
    --output json > "$RESULT_FILE"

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
    sys.exit("Expected exactly one ECS task")

print(tasks[0]["taskArn"])
PY
)"

printf '%s\n' "$TASK_ARN" \
  > artifacts/migration/verify-task-arn.txt

echo "[SUCCESS] Verification task submitted"

printf '%s\n' "$TASK_ARN"
