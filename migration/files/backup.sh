#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

SOURCE_DIR="$ROOT_DIR/onprem/files"

BACKUP_DIR="$ROOT_DIR/backups/files"

BASELINE_DIR="$ROOT_DIR/artifacts/baseline"

mkdir -p "$BACKUP_DIR" "$BASELINE_DIR"

TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"

BACKUP_FILE="$BACKUP_DIR/attachments-${TIMESTAMP}.tar.gz"

echo "[INFO] Generating attachment checksums"

# 상대 경로를 사용하여 AWS 이전 후에도 비교 가능하도록 구성
(
    cd "$SOURCE_DIR"

    find . -type f ! -name '.gitkeep' -print0 \
        | LC_ALL=C sort -z \
        | xargs -0 -r sha256sum
) > "$BASELINE_DIR/source-files.sha256"

# 체크섬 목록이 비어 있지 않은지 확인
test -s "$BASELINE_DIR/source-files.sha256"

echo "[INFO] Creating attachment archive"

# 첨부 파일을 압축하여 별도 백업 생성
tar \
    --exclude='./.gitkeep' \
    -czf "$BACKUP_FILE" \
    -C "$SOURCE_DIR" .

# 압축 파일 목록 확인
tar -tzf "$BACKUP_FILE" > /dev/null

# 전체 압축 파일 체크섬 생성
sha256sum "$BACKUP_FILE" > "${BACKUP_FILE}.sha256"

# 원본 파일 개수 기록
find "$SOURCE_DIR" \
    -type f \
    ! -name '.gitkeep' \
    | wc -l > "$BASELINE_DIR/source-file-count.txt"

echo "[SUCCESS] File backup completed"

echo "[INFO] Attachment count"

cat "$BASELINE_DIR/source-file-count.txt"

ls -lh "$BACKUP_FILE"
