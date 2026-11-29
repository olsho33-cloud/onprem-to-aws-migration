#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

TFVARS="$TF_DIR/application.auto.tfvars"

CLUSTER="$(
  terraform -chdir="$TF_DIR" \
    output -raw ecs_cluster_name
)"

SERVICE="$(
  terraform -chdir="$TF_DIR" \
    output -raw application_service_name
)"

APP_REPO="$(
  terraform -chdir="$TF_DIR" \
    output -raw application_repository_url
)"

# 현재 실제 서비스에서 사용하는 Task Definition 조회
TASK_DEFINITION="$(
  aws ecs describe-services \
    --cluster "$CLUSTER" \
    --services "$SERVICE" \
    --query 'services[0].taskDefinition' \
    --output text
)"

# Application Container의 실제 이미지 조회
IMAGE="$(
  aws ecs describe-task-definition \
    --task-definition "$TASK_DEFINITION" \
    --query "taskDefinition.containerDefinitions[?name=='application'].image | [0]" \
    --output text
)"

# 예상한 Application ECR Repository인지 확인
if [[ "$IMAGE" != "${APP_REPO}:"* ]]
then
  echo "[ERROR] Unexpected repository: $IMAGE"
  exit 1
fi

IMAGE_TAG="${IMAGE##*:}"

if [[ ! "$IMAGE_TAG" =~ ^sha-[0-9a-f]{40}$ ]]
then
  echo "[ERROR] Unexpected deployment image tag"
  exit 1
fi

# 기존 변수는 유지하고 이미지 태그만 수정
python3 - "$TFVARS" "$IMAGE_TAG" <<'PY'
import os
import re
import sys
import tempfile

from pathlib import Path

path = Path(sys.argv[1])
tag = sys.argv[2]

original = path.read_text()

updated, count = re.subn(
    r'(?m)^([ \t]*application_image_tag[ \t]*=[ \t]*)"[^"]+"',
    lambda match: match.group(1) + '"' + tag + '"',
    original
)

if count != 1:
    raise SystemExit("Unexpected tfvars format")

fd, temporary = tempfile.mkstemp(dir=path.parent)

try:
    with os.fdopen(fd, "w") as file:
        file.write(updated)

    os.chmod(temporary, 0o600)
    os.replace(temporary, path)

finally:
    if os.path.exists(temporary):
        os.unlink(temporary)

print(f"application_image_tag = {tag}")
PY

terraform -chdir="$TF_DIR" fmt \
  application.auto.tfvars

terraform -chdir="$TF_DIR" validate

terraform -chdir="$TF_DIR" plan \
  -out=reconcile.tfplan

echo
echo "Review reconcile.tfplan before applying."
echo "Do not approve unrelated infrastructure changes."
echo "Terraform may register another task revision."
