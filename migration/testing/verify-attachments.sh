#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

OUTPUT_DIR="$ROOT_DIR/artifacts/baseline"

mkdir -p "$OUTPUT_DIR"

# DB에 등록된 첨부 파일 이름 추출
docker compose exec -T postgres sh -c '
    psql \
        -X \
        -U "$POSTGRES_USER" \
        -d "$POSTGRES_DB" \
        -At \
        -v ON_ERROR_STOP=1 \
        -c "SELECT object_key FROM attachments"
' | LC_ALL=C sort > "$OUTPUT_DIR/db-attachments.txt"

# 실제 로컬 파일 이름 추출
find onprem/files \
    -type f \
    ! -name '.gitkeep' \
    -printf '%P\n' \
    | LC_ALL=C sort > "$OUTPUT_DIR/local-attachments.txt"

# DB 메타데이터와 실제 파일 목록 비교
if diff -u \
    "$OUTPUT_DIR/db-attachments.txt" \
    "$OUTPUT_DIR/local-attachments.txt"
then
    echo "[SUCCESS] All attachment records match local files"
else
    echo "[ERROR] Attachment mismatch detected"
    exit 1
fi
