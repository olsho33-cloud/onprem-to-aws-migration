import hashlib
import json
import logging
import os
import re
import subprocess
import tempfile

from pathlib import Path

import boto3


# ==========================================
# 1. Configuration
# ==========================================

logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s %(message)s"
)

AWS_REGION = os.environ["AWS_REGION"]

MIGRATION_BUCKET = os.environ["MIGRATION_BUCKET"]

DB_HOST = os.environ["DB_HOST"]

DB_PORT = os.environ.get("DB_PORT", "5432")

DB_NAME = os.environ["DB_NAME"]

DB_SECRET_ARN = os.environ["DB_SECRET_ARN"]

EXPORT_KEY = os.environ["EXPORT_KEY"]

CA_FILE = "/etc/ssl/certs/rds-global-bundle.pem"


# ==========================================
# 2. Database Credentials
# ==========================================

def database_env():

    client = boto3.client(
        "secretsmanager",
        region_name=AWS_REGION
    )

    response = client.get_secret_value(
        SecretId=DB_SECRET_ARN
    )

    secret = json.loads(
        response["SecretString"]
    )

    # 비밀번호를 명령어 인자로 전달하지 않고
    # PostgreSQL 환경 변수로 전달한다.

    return {
        **os.environ,
        "PGHOST": DB_HOST,
        "PGPORT": DB_PORT,
        "PGDATABASE": DB_NAME,
        "PGUSER": secret["username"],
        "PGPASSWORD": secret["password"],
        "PGSSLMODE": "verify-full",
        "PGSSLROOTCERT": CA_FILE,
        "PGCONNECT_TIMEOUT": "10"
    }


# ==========================================
# 3. SHA-256 Checksum
# ==========================================

def checksum(path):

    digest = hashlib.sha256()

    with path.open("rb") as file:

        for chunk in iter(
            lambda: file.read(1024 * 1024),
            b""
        ):
            digest.update(chunk)

    return digest.hexdigest()


# ==========================================
# 4. Database Export
# ==========================================

def main():

    # Rollback 전용 S3 경로만 허용
    if not re.fullmatch(
        r"rollback/[A-Za-z0-9_-]+\.dump",
        EXPORT_KEY
    ):
        raise RuntimeError("Invalid export key")

    env = database_env()

    # 실제 PostgreSQL 연결에 TLS가 적용됐는지 확인
    tls = subprocess.check_output(
        [
            "psql",
            "-X",
            "-Atq",
            "-v", "ON_ERROR_STOP=1",
            "-c",
            """
            SELECT ssl
            FROM pg_stat_ssl
            WHERE pid = pg_backend_pid();
            """
        ],
        env=env,
        text=True
    ).strip()

    if tls != "t":
        raise RuntimeError("TLS verification failed")

    logging.info("Database TLS verified")

    s3 = boto3.client(
        "s3",
        region_name=AWS_REGION
    )

    with tempfile.TemporaryDirectory() as directory:

        backup = Path(directory) / "database.dump"

        # Custom Format을 사용하여 pg_restore로 복원
        # AWS 전용 소유권 및 권한 정보는 제외

        subprocess.run(
            [
                "pg_dump",
                "--format=custom",
                "--no-owner",
                "--no-privileges",
                "--file", str(backup)
            ],
            env=env,
            check=True
        )

        if backup.stat().st_size == 0:
            raise RuntimeError("Empty backup")

        # 백업 파일 구조 확인
        subprocess.run(
            [
                "pg_restore",
                "--list",
                str(backup)
            ],
            stdout=subprocess.DEVNULL,
            check=True
        )

        digest = checksum(backup)

        logging.info(
            "Backup created: %s bytes",
            backup.stat().st_size
        )

        # S3 서버 측 암호화 및 체크섬 사용
        s3.upload_file(
            str(backup),
            MIGRATION_BUCKET,
            EXPORT_KEY,
            ExtraArgs={
                "ServerSideEncryption": "AES256",
                "ChecksumAlgorithm": "SHA256"
            }
        )

        # 복원 시 검증할 SHA-256 파일 저장
        checksum_body = (
            f"{digest}  {Path(EXPORT_KEY).name}\n"
        ).encode()

        s3.put_object(
            Bucket=MIGRATION_BUCKET,
            Key=EXPORT_KEY + ".sha256",
            Body=checksum_body,
            ServerSideEncryption="AES256",
            ChecksumAlgorithm="SHA256"
        )

        logging.info("Export key: %s", EXPORT_KEY)

        logging.info("Backup SHA256: %s", digest)

    logging.info("EXPORT_SUCCESS")


if __name__ == "__main__":
    main()
