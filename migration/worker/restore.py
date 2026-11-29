import os
import re
import json
import hashlib
import logging
import tempfile
import subprocess

from pathlib import Path

import boto3


# ==========================================
# Logging
# ==========================================

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s"
)

logger = logging.getLogger(__name__)


# ==========================================
# Environment Variables
# ==========================================

AWS_REGION = os.environ["AWS_REGION"]

BUCKET = os.environ["MIGRATION_BUCKET"]

DB_HOST = os.environ["DB_HOST"]
DB_PORT = os.environ["DB_PORT"]
DB_NAME = os.environ["DB_NAME"]

SECRET_ARN = os.environ["DB_SECRET_ARN"]

# ECS RunTask의 환경 변수 Override로 전달
BACKUP_KEY = os.environ["BACKUP_KEY"]

EXPECTED_SHA256 = os.environ["BACKUP_SHA256"].lower()

# Dockerfile에서 설치한 RDS CA 인증서
CA_FILE = "/etc/ssl/certs/rds-global-bundle.pem"


# ==========================================
# Input Validation
# ==========================================

if not BACKUP_KEY.startswith("database/"):
    raise RuntimeError("Invalid backup key")

if not re.fullmatch(r"[a-f0-9]{64}", EXPECTED_SHA256):
    raise RuntimeError("Invalid SHA-256 checksum")


# ==========================================
# AWS Clients
# ==========================================

# ECS Task Role을 통한 인증
# AWS Access Key를 직접 사용하지 않음

s3 = boto3.client(
    "s3",
    region_name=AWS_REGION
)

secrets = boto3.client(
    "secretsmanager",
    region_name=AWS_REGION
)


# ==========================================
# SHA-256 Checksum
# ==========================================

def calculate_sha256(path):

    digest = hashlib.sha256()

    with open(path, "rb") as file:

        for chunk in iter(
            lambda: file.read(1024 * 1024),
            b""
        ):
            digest.update(chunk)

    return digest.hexdigest()


# ==========================================
# PostgreSQL Command
# ==========================================

def run_command(command, env, capture=False):

    return subprocess.run(
        command,
        env=env,
        check=True,
        text=True,
        capture_output=capture
    )


# ==========================================
# Main Migration
# ==========================================

def main():

    logger.info("Starting migration worker")

    # --------------------------------------
    # 1. DB Secret 조회
    # --------------------------------------

    secret = secrets.get_secret_value(
        SecretId=SECRET_ARN
    )

    credentials = json.loads(
        secret["SecretString"]
    )

    # 비밀번호를 명령어 인자에 직접 전달하지 않음
    db_env = os.environ.copy()

    db_env.update({
        "PGHOST": DB_HOST,
        "PGPORT": DB_PORT,
        "PGDATABASE": DB_NAME,
        "PGUSER": credentials["username"],
        "PGPASSWORD": credentials["password"],
        "PGSSLMODE": "verify-full",
        "PGSSLROOTCERT": CA_FILE,
        "PGCONNECT_TIMEOUT": "10"
    })

    logger.info("Database credentials loaded")

    # --------------------------------------
    # 2. RDS 연결 및 TLS 확인
    # --------------------------------------

    result = run_command(
        [
            "psql",
            "-X",
            "-At",
            "-v", "ON_ERROR_STOP=1",
            "-c",
            "SELECT ssl FROM pg_stat_ssl "
            "WHERE pid = pg_backend_pid();"
        ],
        db_env,
        capture=True
    )

    if result.stdout.strip() != "t":
        raise RuntimeError("TLS verification failed")

    logger.info("RDS TLS connection verified")

    # --------------------------------------
    # 3. 대상 DB가 비어 있는지 확인
    # --------------------------------------

    result = run_command(
        [
            "psql",
            "-X",
            "-At",
            "-v", "ON_ERROR_STOP=1",
            "-c",
            "SELECT COUNT(*) "
            "FROM pg_catalog.pg_tables "
            "WHERE schemaname NOT IN "
            "('pg_catalog', 'information_schema') "
            "AND schemaname NOT LIKE 'pg_toast%';"
        ],
        db_env,
        capture=True
    )

    if result.stdout.strip() != "0":

        raise RuntimeError(
            "Target database is not empty. "
            "Restore aborted to prevent data loss."
        )

    logger.info("Target database is empty")

    # --------------------------------------
    # 4. 백업 다운로드
    # --------------------------------------

    with tempfile.TemporaryDirectory() as directory:

        backup_file = Path(directory) / "orders.dump"

        logger.info("Downloading database backup")

        s3.download_file(
            BUCKET,
            BACKUP_KEY,
            str(backup_file)
        )

        # ----------------------------------
        # 5. 체크섬 검증
        # ----------------------------------

        actual_sha256 = calculate_sha256(
            backup_file
        )

        if actual_sha256 != EXPECTED_SHA256:

            raise RuntimeError(
                "Backup checksum mismatch"
            )

        logger.info("Backup checksum verified")

        # ----------------------------------
        # 6. PostgreSQL 복원
        # ----------------------------------

        logger.info("Starting PostgreSQL restore")

        run_command(
            [
                "pg_restore",
                "--dbname", DB_NAME,
                "--no-owner",
                "--no-privileges",
                "--exit-on-error",
                "--single-transaction",
                str(backup_file)
            ],
            db_env
        )

        logger.info("PostgreSQL restore completed")

    # --------------------------------------
    # 7. 복원 데이터 개수 확인
    # --------------------------------------

    result = run_command(
        [
            "psql",
            "-X",
            "-At",
            "-v", "ON_ERROR_STOP=1",
            "-c",
            "SELECT COUNT(*) FROM public.orders;"
        ],
        db_env,
        capture=True
    )

    logger.info(
        "Restored order count: %s",
        result.stdout.strip()
    )

    logger.info("MIGRATION_SUCCESS")


if __name__ == "__main__":

    try:
        main()

    except Exception as exc:

        # 인증 정보가 로그에 노출되지 않도록
        # 예외 유형만 기록
        logger.error(
            "MIGRATION_FAILED: %s",
            type(exc).__name__
        )

        raise SystemExit(1)
