import os
import re
import json
import secrets
import logging
import subprocess

import boto3

from botocore.exceptions import ClientError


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

DB_HOST = os.environ["DB_HOST"]
DB_PORT = os.environ["DB_PORT"]
DB_NAME = os.environ["DB_NAME"]

MASTER_SECRET_ARN = os.environ["DB_SECRET_ARN"]

APP_SECRET_ARN = os.environ["APP_DB_SECRET_ARN"]

# [프로젝트별 수정]
APP_USERNAME = "orders_app"

CA_FILE = "/etc/ssl/certs/rds-global-bundle.pem"


# ==========================================
# Secrets Manager Client
# ==========================================

client = boto3.client(
    "secretsmanager",
    region_name=AWS_REGION
)


# ==========================================
# Database Connection Environment
# ==========================================

def database_env(credentials):

    env = os.environ.copy()

    env.update({
        "PGHOST": DB_HOST,
        "PGPORT": DB_PORT,
        "PGDATABASE": DB_NAME,
        "PGUSER": credentials["username"],
        "PGPASSWORD": credentials["password"],
        "PGSSLMODE": "verify-full",
        "PGSSLROOTCERT": CA_FILE,
        "PGCONNECT_TIMEOUT": "10"
    })

    return env


# ==========================================
# PostgreSQL Command
# ==========================================

def execute_sql(sql, credentials):

    # SQL을 명령어 인자가 아닌 표준 입력으로 전달
    # 비밀번호가 프로세스 명령어에 노출되는 것을 방지
    return subprocess.run(
        [
            "psql",
            "-X",
            "-Atq",
            "-v", "ON_ERROR_STOP=1"
        ],
        input=sql,
        env=database_env(credentials),
        text=True,
        capture_output=True,
        check=True
    ).stdout.strip()


# ==========================================
# Application Secret
# ==========================================

def get_or_create_app_secret():

    try:

        response = client.get_secret_value(
            SecretId=APP_SECRET_ARN
        )

        credentials = json.loads(
            response["SecretString"]
        )

        logger.info("Existing application secret loaded")

    except ClientError as exc:

        code = exc.response["Error"]["Code"]

        if code != "ResourceNotFoundException":
            raise

        # 256-bit 난수 기반 비밀번호
        credentials = {
            "username": APP_USERNAME,
            "password": secrets.token_hex(32)
        }

        client.put_secret_value(
            SecretId=APP_SECRET_ARN,
            SecretString=json.dumps(credentials)
        )

        logger.info("Application secret initialized")

    # SQL에 안전하게 삽입할 수 있는 값만 허용
    if credentials["username"] != APP_USERNAME:
        raise RuntimeError("Unexpected application username")

    if not re.fullmatch(
        r"[a-f0-9]{64}",
        credentials["password"]
    ):
        raise RuntimeError("Invalid application password format")

    return credentials


# ==========================================
# Main
# ==========================================

def main():

    logger.info("Starting application DB configuration")

    # 1. RDS 관리자 인증 정보 조회
    response = client.get_secret_value(
        SecretId=MASTER_SECRET_ARN
    )

    master = json.loads(
        response["SecretString"]
    )

    # 2. 애플리케이션 인증 정보 생성 또는 재사용
    app = get_or_create_app_secret()

    password = app["password"]

    # 현재 실습에서 사용하는 DB 이름 검증
    if not re.fullmatch(
        r"[a-z_][a-z0-9_]*",
        DB_NAME
    ):
        raise RuntimeError("Invalid database name")

    # 3. 계정 생성 및 최소 권한 부여
    sql = f"""
    BEGIN;

    DO $block$
    BEGIN
        IF NOT EXISTS (
            SELECT 1
            FROM pg_roles
            WHERE rolname = 'orders_app'
        ) THEN
            CREATE ROLE orders_app;
        END IF;
    END
    $block$;

    ALTER ROLE orders_app
        WITH LOGIN
        PASSWORD '{password}'
        NOCREATEDB
        NOCREATEROLE
        NOINHERIT;

    -- 관리자 권한이 없는 일반 역할인지 검증
    DO $check$
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM pg_roles
            WHERE rolname = 'orders_app'
              AND (
                  rolsuper
                  OR rolreplication
                  OR rolbypassrls
                  OR rolcreatedb
                  OR rolcreaterole
              )
        ) THEN
            RAISE EXCEPTION 'Unexpected privileged application role';
        END IF;
    END
    $check$;

    -- 기존 직접 부여 권한 초기화
    REVOKE ALL PRIVILEGES
        ON DATABASE "{DB_NAME}"
        FROM orders_app;

    REVOKE ALL PRIVILEGES
        ON SCHEMA public
        FROM orders_app;

    REVOKE ALL PRIVILEGES
        ON ALL TABLES IN SCHEMA public
        FROM orders_app;

    REVOKE ALL PRIVILEGES
        ON ALL SEQUENCES IN SCHEMA public
        FROM orders_app;

    -- PUBLIC을 통한 불필요한 객체 생성 차단
    REVOKE CREATE ON SCHEMA public FROM PUBLIC;

    -- 일반 사용자의 임시 테이블 생성 차단
    REVOKE TEMPORARY
        ON DATABASE "{DB_NAME}"
        FROM PUBLIC;

    -- DB 연결 권한
    GRANT CONNECT
        ON DATABASE "{DB_NAME}"
        TO orders_app;

    -- public 스키마 접근 권한
    GRANT USAGE
        ON SCHEMA public
        TO orders_app;

    -- 조회 API에 필요한 테이블 권한
    GRANT SELECT ON
        public.customers,
        public.products,
        public.orders,
        public.order_items,
        public.attachments
        TO orders_app;

    -- 주문 등록 권한
    GRANT INSERT ON
        public.orders,
        public.order_items
        TO orders_app;

    -- 상품 재고 컬럼만 수정 허용
    GRANT UPDATE (stock)
        ON public.products
        TO orders_app;

    -- BIGSERIAL ID 생성에 필요한 시퀀스 권한
    GRANT USAGE ON SEQUENCE
        public.orders_id_seq,
        public.order_items_id_seq
        TO orders_app;

    COMMIT;
    """

    execute_sql(sql, master)

    logger.info("Application database role configured")

    # 4. 애플리케이션 계정으로 직접 접속
    result = execute_sql(
        "SELECT current_user;",
        app
    )

    if result != APP_USERNAME:
        raise RuntimeError("Unexpected database identity")

    logger.info("Application database login verified")

    # 5. TLS 연결 확인
    result = execute_sql(
        """
        SELECT ssl
        FROM pg_stat_ssl
        WHERE pid = pg_backend_pid();
        """,
        app
    )

    if result != "t":
        raise RuntimeError("TLS verification failed")

    logger.info("Application TLS connection verified")

    # 6. 실제 조회 권한 확인
    count = execute_sql(
        "SELECT COUNT(*) FROM public.orders;",
        app
    )

    logger.info("Application order count: %s", count)

    # 7. 허용 및 차단 권한 확인
    result = execute_sql(
        """
        SELECT
            has_table_privilege(
                current_user, 'public.orders', 'SELECT'
            )
            AND has_table_privilege(
                current_user, 'public.orders', 'INSERT'
            )
            AND has_table_privilege(
                current_user, 'public.order_items', 'INSERT'
            )
            AND has_column_privilege(
                current_user, 'public.products', 'stock', 'UPDATE'
            )
            AND has_sequence_privilege(
                current_user, 'public.orders_id_seq', 'USAGE'
            )
            AND has_sequence_privilege(
                current_user, 'public.order_items_id_seq', 'USAGE'
            )
            AND NOT has_table_privilege(
                current_user, 'public.orders', 'DELETE'
            )
            AND NOT has_table_privilege(
                current_user, 'public.orders', 'UPDATE'
            )
            AND NOT has_column_privilege(
                current_user, 'public.products', 'price', 'UPDATE'
            )
            AND NOT has_schema_privilege(
                current_user, 'public', 'CREATE'
            )
            AND NOT has_database_privilege(
                current_user, current_database(), 'CREATE'
            )
            AND NOT has_database_privilege(
                current_user, current_database(), 'TEMP'
            );
        """,
        app
    )

    if result != "t":
        raise RuntimeError("Application privilege validation failed")

    logger.info("Least privilege validation passed")

    logger.info("APP_USER_SETUP_SUCCESS")


if __name__ == "__main__":

    try:
        main()

    except subprocess.CalledProcessError as exc:

        # SQL 오류 메시지 중 ERROR 및 SQLSTATE만 추출
        # SQL 문장, DETAIL, CONTEXT 등은 출력하지 않음
        for line in (exc.stderr or "").splitlines():

            if line.startswith(("ERROR:", "FATAL:")):

                # 생성된 64자리 비밀번호 마스킹
                safe_line = re.sub(
                    r"[a-fA-F0-9]{64}",
                    "[REDACTED]",
                    line
                )

                logger.error("PostgreSQL: %s", safe_line)

        raise SystemExit(1)

    except Exception as exc:

        # SQL 및 비밀번호가 로그에 출력되지 않도록
        # 예외 유형만 기록
        logger.error(
            "APP_USER_SETUP_FAILED: %s",
            type(exc).__name__
        )

        raise SystemExit(1)
