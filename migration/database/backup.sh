#!/usr/bin/env bash

# 명령 실패, 미정의 변수, 파이프라인 오류 감지
set -Eeuo pipefail

# 생성되는 백업 파일의 접근 권한 제한
umask 077

# 현재 스크립트 위치를 기준으로 프로젝트 루트 탐색
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cd "$ROOT_DIR"

BACKUP_DIR="$ROOT_DIR/backups/database"

mkdir -p "$BACKUP_DIR"

# 백업 파일 이름에 UTC 시간 사용
TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"

BACKUP_FILE="$BACKUP_DIR/orders-${TIMESTAMP}.dump"

TEMP_FILE="$(mktemp "$BACKUP_DIR/.orders-XXXXXX")"

# 실패하거나 종료될 경우 임시 파일 삭제
trap 'rm -f "$TEMP_FILE"' EXIT

echo "[INFO] Starting PostgreSQL backup"

# Docker Compose의 postgres 서비스 참조
# 컨테이너 내부의 POSTGRES_USER와 POSTGRES_DB 사용
docker compose exec -T postgres sh -c '
    pg_dump \
        --username="$POSTGRES_USER" \
        --dbname="$POSTGRES_DB" \
        --format=custom \
        --no-owner \
        --no-privileges
' > "$TEMP_FILE"

# 백업 파일이 비어 있지 않은지 확인
test -s "$TEMP_FILE"

# pg_restore로 백업 파일의 목록을 읽을 수 있는지 확인
docker compose exec -T postgres \
    pg_restore --list < "$TEMP_FILE" > /dev/null

# 검증 성공 후 최종 백업 파일로 이동
mv "$TEMP_FILE" "$BACKUP_FILE"

# 백업 파일의 SHA-256 체크섬 생성
sha256sum "$BACKUP_FILE" > "${BACKUP_FILE}.sha256"

echo "[SUCCESS] Backup completed"

ls -lh "$BACKUP_FILE"

echo "[INFO] Backup checksum"

cat "${BACKUP_FILE}.sha256"
