import os
import json
import logging
import subprocess

from pathlib import Path

import boto3


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s"
)

logger = logging.getLogger(__name__)


def main():

    # ECS Task Role을 사용하여 관리자 Secret 조회
    secrets = boto3.client(
        "secretsmanager",
        region_name=os.environ["AWS_REGION"]
    )

    response = secrets.get_secret_value(
        SecretId=os.environ["DB_SECRET_ARN"]
    )

    credentials = json.loads(response["SecretString"])

    # PostgreSQL 연결 환경 변수
    db_env = os.environ.copy()

    db_env.update({
        "PGHOST": os.environ["DB_HOST"],
        "PGPORT": os.environ["DB_PORT"],
        "PGDATABASE": os.environ["DB_NAME"],
        "PGUSER": credentials["username"],
        "PGPASSWORD": credentials["password"],
        "PGSSLMODE": "verify-full",
        "PGSSLROOTCERT":
            "/etc/ssl/certs/rds-global-bundle.pem",
        "PGCONNECT_TIMEOUT": "10"
    })

    # STEP 4에서 작성한 동일한 검증 SQL 사용
    sql = Path("/worker/baseline.sql").read_text()

    result = subprocess.run(
        [
            "psql",
            "-X",
            "--no-align",
            "--tuples-only",
            "--quiet",
            "--field-separator=|",
            "--set=ON_ERROR_STOP=1"
        ],
        input=sql,
        env=db_env,
        text=True,
        capture_output=True,
        check=True
    )

    # CloudWatch Logs에서 검증 결과를 구분할 수 있도록
    # BASELINE| 접두어 추가
    for line in result.stdout.splitlines():

        if line.strip():
            print(f"BASELINE|{line}", flush=True)

    logger.info("VERIFICATION_SUCCESS")


if __name__ == "__main__":

    try:
        main()

    except Exception as exc:

        logger.error(
            "VERIFICATION_FAILED: %s",
            type(exc).__name__
        )

        raise SystemExit(1)
