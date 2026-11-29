#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

BUCKET="$(
  terraform -chdir="$TF_DIR" \
    output -raw migration_bucket_name
)"

EXPORT_KEY="$(
  cat artifacts/rollback/export-key.txt
)"

if [[ ! "$EXPORT_KEY" =~ ^rollback/[A-Za-z0-9_-]+\.dump$ ]]
then
  echo "[ERROR] Invalid export key"
  exit 1
fi

FILENAME="${EXPORT_KEY##*/}"

DEST="$ROOT_DIR/backups/rollback"

mkdir -p "$DEST"

TEMP_DIR="$(mktemp -d "$DEST/.download-XXXXXX")"

trap 'rm -rf "$TEMP_DIR"' EXIT

# S3 백업 및 체크섬 다운로드

aws s3 cp \
  "s3://${BUCKET}/${EXPORT_KEY}" \
  "$TEMP_DIR/$FILENAME" \
  --checksum-mode ENABLED \
  --only-show-errors

aws s3 cp \
  "s3://${BUCKET}/${EXPORT_KEY}.sha256" \
  "$TEMP_DIR/${FILENAME}.sha256" \
  --checksum-mode ENABLED \
  --only-show-errors

# 다운로드된 파일 무결성 검증

(
  cd "$TEMP_DIR"

  sha256sum -c "${FILENAME}.sha256"
)

# PostgreSQL 백업 구조 검증

docker compose exec -T postgres \
  pg_restore --list \
  < "$TEMP_DIR/$FILENAME" \
  > /dev/null

mv "$TEMP_DIR/$FILENAME" "$DEST/$FILENAME"

mv "$TEMP_DIR/${FILENAME}.sha256" \
  "$DEST/${FILENAME}.sha256"

printf '%s\n' "$DEST/$FILENAME" \
  > artifacts/rollback/local-backup-path.txt

echo "ROLLBACK_BACKUP_VALIDATED"
