#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

BACKUP_FILE="$(
  cat artifacts/rollback/local-backup-path.txt
)"

test -s "$BACKUP_FILE"

# ==========================================
# 1. Backup Checksum
# ==========================================

(
  cd "$(dirname "$BACKUP_FILE")"

  sha256sum -c "$(basename "$BACKUP_FILE").sha256"
)

# ==========================================
# 2. Verify Empty Recovery Database
# ==========================================

TABLE_COUNT="$(
  docker compose exec -T postgres sh -c '
    psql \
      -X -Atq \
      --username="$POSTGRES_USER" \
      --dbname=orders_recovery \
      --set=ON_ERROR_STOP=1 \
      --command="
        SELECT count(*)
        FROM pg_tables
        WHERE schemaname NOT IN (
          '\''pg_catalog'\'',
          '\''information_schema'\''
        );
      "
  '
)"

if [[ "$TABLE_COUNT" != "0" ]]
then
  echo "[ERROR] Recovery database is not empty"
  exit 1
fi

# ==========================================
# 3. Restore Database
# ==========================================

# 원본 orders DB가 아닌 orders_recovery에만 복원
# Single Transaction으로 복원 중 오류 발생 시
# 부분 복원 상태가 남는 것을 방지

docker compose exec -T postgres sh -c '
  pg_restore \
    --username="$POSTGRES_USER" \
    --dbname=orders_recovery \
    --no-owner \
    --no-privileges \
    --exit-on-error \
    --single-transaction
' < "$BACKUP_FILE"

echo "[PASS] Recovery database restored"

# ==========================================
# 4. Capture Recovery Baseline
# ==========================================

TEMP_FILE="$(mktemp artifacts/rollback/.baseline-XXXXXX)"

trap 'rm -f "$TEMP_FILE"' EXIT

docker compose exec -T postgres sh -c '
  psql \
    -X \
    --username="$POSTGRES_USER" \
    --dbname=orders_recovery \
    --set=ON_ERROR_STOP=1 \
    --no-align \
    --tuples-only \
    --quiet \
    --field-separator="|"
' < migration/testing/baseline.sql \
  > "$TEMP_FILE"

test -s "$TEMP_FILE"

mv "$TEMP_FILE" \
  artifacts/rollback/recovered-db.txt

echo "LOCAL_RESTORE_COMPLETED"
