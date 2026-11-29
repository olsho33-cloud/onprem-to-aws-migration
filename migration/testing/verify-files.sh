#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# ==========================================
# 1. 작업 환경 설정
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

BASELINE_DIR="$ROOT_DIR/artifacts/baseline"

S3_PREFIX="attachments"

# Storage Module의 Application Bucket Output 참조
APP_BUCKET="$(
  terraform -chdir="$TF_DIR" \
    output -raw application_bucket_name
)"

[[ -n "$APP_BUCKET" ]]

[[ -s "$BASELINE_DIR/source-files.sha256" ]]

[[ -s "$BASELINE_DIR/source-file-count.txt" ]]

[[ -s "$BASELINE_DIR/db-attachments.txt" ]]

# 이전 DB 검증 결과 확인
cmp \
  "$BASELINE_DIR/source-db.txt" \
  "$BASELINE_DIR/target-db.txt"

# ==========================================
# 2. 임시 다운로드 디렉터리 생성
# ==========================================

TEMP_DIR="$(mktemp -d)"

# 스크립트 종료 시 임시 파일 자동 제거
trap 'rm -rf -- "$TEMP_DIR"' EXIT

DOWNLOAD_DIR="$TEMP_DIR/downloaded"

mkdir -p "$DOWNLOAD_DIR"

# ==========================================
# 3. S3 객체 목록 조회
# ==========================================

echo "[INFO] Retrieving S3 object inventory"

aws s3api list-objects-v2 \
  --bucket "$APP_BUCKET" \
  --prefix "${S3_PREFIX}/" \
  --output json \
  > "$TEMP_DIR/s3-objects.json"

# S3 Object Key에서 attachments/ 접두어 제거
# DB의 object_key와 비교 가능한 형태로 변환
python3 - \
  "$TEMP_DIR/s3-objects.json" \
  "$S3_PREFIX" \
  "$BASELINE_DIR/s3-attachments.txt" <<'PY'
import json
import sys

from pathlib import Path

data = json.loads(Path(sys.argv[1]).read_text())

prefix = sys.argv[2] + "/"

output = Path(sys.argv[3])

keys = [
    item["Key"].removeprefix(prefix)
    for item in data.get("Contents", [])
]

output.write_text(
    "".join(key + "\n" for key in sorted(keys))
)
PY

# ==========================================
# 4. S3 객체 개수 검증
# ==========================================

EXPECTED_COUNT="$(
  cat "$BASELINE_DIR/source-file-count.txt"
)"

S3_COUNT="$(
  wc -l < "$BASELINE_DIR/s3-attachments.txt"
)"

if [[ "$EXPECTED_COUNT" -ne "$S3_COUNT" ]]
then
  echo "[ERROR] S3 object count mismatch"

  echo "Expected: $EXPECTED_COUNT"

  echo "Actual: $S3_COUNT"

  exit 1
fi

echo "[PASS] S3 object count: $S3_COUNT"

# ==========================================
# 5. DB 메타데이터와 S3 객체 비교
# ==========================================

# 정렬 방식 차이를 방지하기 위해 동일한 기준 사용
LC_ALL=C sort \
  "$BASELINE_DIR/db-attachments.txt" \
  > "$TEMP_DIR/db-attachments-sorted.txt"

LC_ALL=C sort \
  "$BASELINE_DIR/s3-attachments.txt" \
  > "$TEMP_DIR/s3-attachments-sorted.txt"

diff -u \
  "$TEMP_DIR/db-attachments-sorted.txt" \
  "$TEMP_DIR/s3-attachments-sorted.txt"

echo "[PASS] Database metadata matches S3 objects"

# ==========================================
# 6. S3 파일 다운로드
# ==========================================

echo "[INFO] Downloading S3 files for validation"

aws s3 sync \
  "s3://${APP_BUCKET}/${S3_PREFIX}/" \
  "$DOWNLOAD_DIR/" \
  --checksum-mode ENABLED \
  --only-show-errors

# ==========================================
# 7. 대상 파일 SHA-256 생성
# ==========================================

(
  cd "$DOWNLOAD_DIR"

  find . \
    -type f \
    -print0 \
    | LC_ALL=C sort -z \
    | xargs -0 -r sha256sum

) > "$BASELINE_DIR/target-files.sha256"

[[ -s "$BASELINE_DIR/target-files.sha256" ]]

# ==========================================
# 8. 원본과 대상 파일 비교
# ==========================================

diff -u \
  "$BASELINE_DIR/source-files.sha256" \
  "$BASELINE_DIR/target-files.sha256"

echo "[PASS] All file checksums match"

# ==========================================
# 9. 최종 결과 기록
# ==========================================

printf '%s\n' "$S3_COUNT" \
  > "$BASELINE_DIR/target-file-count.txt"

echo "[SUCCESS] FILE_MIGRATION_VALIDATION_PASSED"
