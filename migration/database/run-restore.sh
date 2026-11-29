#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# 프로젝트 루트 디렉터리 탐색
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

# 실행 인자로 S3 Object Key와 SHA-256 값 전달
BACKUP_KEY="${1:?Usage: run-restore.sh BACKUP_KEY SHA256}"
BACKUP_SHA256="${2:?SHA256 is required}"

# 입력값 검증
[[ "$BACKUP_KEY" == database/* ]]
[[ "$BACKUP_SHA256" =~ ^[a-f0-9]{64}$ ]]

# Terraform Root Module Output 참조
CLUSTER="$(
  terraform -chdir="$TF_DIR" output -raw ecs_cluster_name
)"

TASK_DEFINITION="$(
  terraform -chdir="$TF_DIR" output -raw migration_task_definition_arn
)"

MIGRATION_SG="$(
  terraform -chdir="$TF_DIR" output -raw migration_security_group_id
)"

# Network Module에서 생성한 Public Subnet 목록 참조
PUBLIC_SUBNETS="$(
  terraform -chdir="$TF_DIR" output -json public_subnet_ids
)"

# AWS CLI 네트워크 설정 JSON 생성
# Public IP를 할당하지만 Security Group의 Inbound는 차단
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

# Migration Worker에 전달할 환경 변수
OVERRIDES="$(
  python3 - "$BACKUP_KEY" "$BACKUP_SHA256" <<'PY'
import json
import sys

print(json.dumps({
    "containerOverrides": [
        {
            "name": "migration",
            "environment": [
                {
                    "name": "BACKUP_KEY",
                    "value": sys.argv[1]
                },
                {
                    "name": "BACKUP_SHA256",
                    "value": sys.argv[2]
                }
            ]
        }
    ]
}))
PY
)"

mkdir -p artifacts/migration

RESULT_FILE="$(mktemp artifacts/migration/run-task-XXXXXX.json)"

echo "[INFO] Starting migration task" >&2

# ECS 일회성 Fargate Task 실행
aws ecs run-task \
    --cluster "$CLUSTER" \
    --task-definition "$TASK_DEFINITION" \
    --launch-type FARGATE \
    --platform-version "1.4.0" \
    --count 1 \
    --network-configuration "$NETWORK_CONFIG" \
    --overrides "$OVERRIDES" \
    --output json > "$RESULT_FILE"

# RunTask API가 성공하더라도 failures가 존재할 수 있으므로 검증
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
  > artifacts/migration/restore-task-arn.txt

echo "[SUCCESS] Task submitted" >&2

printf '%s\n' "$TASK_ARN"
