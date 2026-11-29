#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# ==========================================
# 1. 프로젝트 경로 설정
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

SOURCE_DIR="$ROOT_DIR/onprem/files"

BASELINE_DIR="$ROOT_DIR/artifacts/baseline"

# [프로젝트별 수정]
# S3 내부에서 첨부 파일을 저장할 경로
S3_PREFIX="attachments"

# ==========================================
# 2. Terraform Output 참조
# ==========================================

# Storage Module에서 생성한 Application Bucket
APP_BUCKET="$(
  terraform -chdir="$TF_DIR" \
    output -raw application_bucket_name
)"

# 빈 변수로 잘못된 AWS 명령 실행 방지
[[ -n "$APP_BUCKET" ]]

[[ -d "$SOURCE_DIR" ]]

[[ -s "$BASELINE_DIR/source-files.sha256" ]]

[[ -s "$BASELINE_DIR/source-file-count.txt" ]]

# ==========================================
# 3. 원본 데이터 검증
# ==========================================

echo "[INFO] Validating source files"

# Symbolic Link를 통한 외부 파일 업로드 방지
if [[ -n "$(find "$SOURCE_DIR" -type l -print -quit)" ]]
then
  echo "[ERROR] Symbolic links are not allowed"
  exit 1
fi

# 기존 마이그레이션 기준과 원본 파일 비교
(
  cd "$SOURCE_DIR"

  sha256sum -c \
    "$BASELINE_DIR/source-files.sha256"
)

EXPECTED_COUNT="$(
  cat "$BASELINE_DIR/source-file-count.txt"
)"

ACTUAL_COUNT="$(
  find "$SOURCE_DIR" \
    -type f \
    ! -name '.gitkeep' \
    -printf '.' | wc -c
)"

if [[ "$EXPECTED_COUNT" -ne "$ACTUAL_COUNT" ]]
then
  echo "[ERROR] Source file count mismatch"
  exit 1
fi

# ==========================================
# 4. 대상 S3 Bucket 검증
# ==========================================

echo "[INFO] Checking destination bucket"

aws s3api head-bucket \
  --bucket "$APP_BUCKET"

# ==========================================
# 5. 파일 업로드
# ==========================================

echo "[INFO] Uploading attachment files"

aws s3 sync \
  "$SOURCE_DIR/" \
  "s3://${APP_BUCKET}/${S3_PREFIX}/" \
  --exclude '.gitkeep' \
  --no-follow-symlinks \
  --sse AES256 \
  --checksum-algorithm SHA256 \
  --only-show-errors

# --delete 옵션을 사용하지 않음
# 기존 대상 객체를 실수로 삭제하는 상황 방지

# ==========================================
# 6. 작업 결과 출력
# ==========================================

echo "[SUCCESS] File upload completed"

echo "Source files: $ACTUAL_COUNT"

echo "Destination: s3://${APP_BUCKET}/${S3_PREFIX}/"
