#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

OUTPUT_DIR="$ROOT_DIR/artifacts/baseline"

mkdir -p "$OUTPUT_DIR"

TEMP_FILE="$(mktemp "$OUTPUT_DIR/.source-XXXXXX")"

trap 'rm -f "$TEMP_FILE"' EXIT

echo "[INFO] Capturing source database baseline"

# baseline.sql을 PostgreSQL 컨테이너에 전달
docker compose exec -T postgres sh -c '
    psql \
        -X \
        --username="$POSTGRES_USER" \
        --dbname="$POSTGRES_DB" \
        --set=ON_ERROR_STOP=1 \
        --no-align \
        --tuples-only \
        --quiet \
        --field-separator="|"
' < migration/testing/baseline.sql > "$TEMP_FILE"

test -s "$TEMP_FILE"

mv "$TEMP_FILE" "$OUTPUT_DIR/source-db.txt"

echo "[SUCCESS] Database baseline generated"

cat "$OUTPUT_DIR/source-db.txt"
