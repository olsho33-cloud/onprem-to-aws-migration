import os
import logging
from pathlib import Path
from contextlib import contextmanager, closing

import boto3
import psycopg2
from psycopg2.extras import RealDictCursor
from botocore.exceptions import ClientError

from flask import Flask, jsonify, request, send_file, Response

app = Flask(__name__)

# 요청 본문 크기 제한
app.config["MAX_CONTENT_LENGTH"] = 1024 * 1024

# 애플리케이션 로그 설정
logging.basicConfig(
    level=os.getenv("LOG_LEVEL", "INFO"),
    format="%(asctime)s %(levelname)s %(message)s"
)

logger = logging.getLogger(__name__)

# ==========================================
# 환경 변수 설정
# ==========================================

# local: 온프레미스 파일 저장소
# s3: AWS S3 저장소
STORAGE_BACKEND = os.getenv("STORAGE_BACKEND", "local")

LOCAL_STORAGE_PATH = Path(
    os.getenv("LOCAL_STORAGE_PATH", "/data/files")
).resolve()

S3_BUCKET = os.getenv("S3_BUCKET", "")
S3_PREFIX = os.getenv("S3_PREFIX", "").strip("/")

if STORAGE_BACKEND not in ("local", "s3"):
    raise RuntimeError("Invalid storage backend")

if STORAGE_BACKEND == "s3" and not S3_BUCKET:
    raise RuntimeError("S3_BUCKET is required")

# ==========================================
# 데이터베이스 연결
# ==========================================

@contextmanager
def get_db():
    # 로컬에서는 Docker Compose의 postgres 서비스 참조
    # AWS에서는 RDS 엔드포인트를 환경 변수로 전달
    conn = psycopg2.connect(
        host=os.environ["DB_HOST"],
        port=os.getenv("DB_PORT", "5432"),
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        sslmode=os.getenv("DB_SSLMODE", "prefer"),
        sslrootcert=os.getenv("DB_SSLROOTCERT"),
        connect_timeout=5,
        cursor_factory=RealDictCursor
    )

    try:
        yield conn
        conn.commit()

    except Exception:
        conn.rollback()
        raise

    finally:
        conn.close()


# ==========================================
# 기본 API
# ==========================================

@app.get("/")
def index():
    return jsonify({
        "service": "orders-migration-api",
        "environment": os.getenv("APP_ENV", "onprem"),
        "storage_backend": STORAGE_BACKEND
    })


# Liveness: 애플리케이션 프로세스 상태 확인
@app.get("/health")
def health():
    return jsonify({"status": "healthy"}), 200


# Readiness: 데이터베이스 연결 가능 여부 확인
@app.get("/ready")
def ready():
    try:
        with get_db() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT 1")

        return jsonify({"status": "ready"}), 200

    except Exception:
        logger.exception("Database readiness check failed")

        return jsonify({
            "status": "not_ready"
        }), 503


# ==========================================
# 주문 목록 조회
# ==========================================

@app.get("/api/v1/orders")
def list_orders():
    limit = request.args.get("limit", 20, type=int)
    offset = request.args.get("offset", 0, type=int)

    limit = min(max(limit, 1), 100)
    offset = max(offset, 0)

    with get_db() as conn:
        with conn.cursor() as cur:

            # orders.customer_id가 customers.id를 참조
            cur.execute("""
                SELECT
                    o.id,
                    o.customer_id,
                    c.name AS customer_name,
                    o.status,
                    o.created_at
                FROM orders o
                JOIN customers c
                    ON o.customer_id = c.id
                ORDER BY o.id
                LIMIT %s OFFSET %s
            """, (limit, offset))

            orders = cur.fetchall()

    return jsonify({
        "count": len(orders),
        "orders": orders
    })


# ==========================================
# 개별 주문 조회
# ==========================================

@app.get("/api/v1/orders/<int:order_id>")
def get_order(order_id):

    with get_db() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT *
                FROM orders
                WHERE id = %s
            """, (order_id,))

            order = cur.fetchone()

            if order is None:
                return jsonify({
                    "error": "Order not found"
                }), 404

            # order_items.order_id가 orders.id를 참조
            cur.execute("""
                SELECT
                    product_id,
                    quantity,
                    unit_price
                FROM order_items
                WHERE order_id = %s
                ORDER BY id
            """, (order_id,))

            order["items"] = cur.fetchall()

    return jsonify(order)


# ==========================================
# 신규 주문 등록
# ==========================================

@app.post("/api/v1/orders")
def create_order():

    # Cutover 과정에서 쓰기 작업을 일시 중단하기 위한 설정
    if os.getenv("READ_ONLY", "false").lower() == "true":
        return jsonify({
            "error": "Service temporarily read-only"
        }), 503

    data = request.get_json(silent=True)

    if not isinstance(data, dict):
        return jsonify({"error": "Invalid JSON"}), 400

    customer_id = data.get("customer_id")
    product_id = data.get("product_id")
    quantity = data.get("quantity", 1)

    if (
        type(customer_id) is not int
        or type(product_id) is not int
        or type(quantity) is not int
        or customer_id <= 0
        or product_id <= 0
        or quantity <= 0
        or quantity > 100
    ):
        return jsonify({
            "error": "Invalid order data"
        }), 400

    with get_db() as conn:
        with conn.cursor() as cur:

            # 고객 존재 여부 확인
            cur.execute("""
                SELECT id
                FROM customers
                WHERE id = %s
            """, (customer_id,))

            if cur.fetchone() is None:
                return jsonify({
                    "error": "Customer not found"
                }), 404

            # 상품 행을 잠가 동시 주문 시 재고 충돌 방지
            cur.execute("""
                SELECT id, price, stock
                FROM products
                WHERE id = %s
                FOR UPDATE
            """, (product_id,))

            product = cur.fetchone()

            if product is None:
                return jsonify({
                    "error": "Product not found"
                }), 404

            if product["stock"] < quantity:
                return jsonify({
                    "error": "Insufficient stock"
                }), 409

            # 신규 주문 생성
            cur.execute("""
                INSERT INTO orders (
                    customer_id,
                    status
                )
                VALUES (%s, 'PENDING')
                RETURNING id
            """, (customer_id,))

            order_id = cur.fetchone()["id"]

            # 신규 주문의 상세 정보 생성
            cur.execute("""
                INSERT INTO order_items (
                    order_id,
                    product_id,
                    quantity,
                    unit_price
                )
                VALUES (%s, %s, %s, %s)
            """, (
                order_id,
                product_id,
                quantity,
                product["price"]
            ))

            # 상품 재고 차감
            cur.execute("""
                UPDATE products
                SET stock = stock - %s
                WHERE id = %s
            """, (quantity, product_id))

    logger.info("Order created: order_id=%s", order_id)

    return jsonify({
        "id": order_id,
        "status": "PENDING"
    }), 201


# ==========================================
# 마이그레이션 검증용 API
# ==========================================

@app.get("/api/v1/stats")
def stats():

    with get_db() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT
                    (SELECT COUNT(*) FROM customers)
                        AS customers,
                    (SELECT COUNT(*) FROM products)
                        AS products,
                    (SELECT COUNT(*) FROM orders)
                        AS orders,
                    (SELECT COUNT(*) FROM order_items)
                        AS order_items,
                    (SELECT COUNT(*) FROM attachments)
                        AS attachments
            """)

            result = cur.fetchone()

    return jsonify(result)


# ==========================================
# 첨부 파일 조회
# ==========================================

@app.get("/api/v1/attachments/<int:attachment_id>")
def get_attachment(attachment_id):

    with get_db() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT object_key
                FROM attachments
                WHERE id = %s
            """, (attachment_id,))

            attachment = cur.fetchone()

    if attachment is None:
        return jsonify({
            "error": "Attachment not found"
        }), 404

    object_key = attachment["object_key"]

    # --------------------------------------
    # 온프레미스: 로컬 파일 저장소
    # --------------------------------------
    if STORAGE_BACKEND == "local":

        file_path = (
            LOCAL_STORAGE_PATH / object_key
        ).resolve()

        # Path Traversal 공격 방지
        if not file_path.is_relative_to(LOCAL_STORAGE_PATH):
            return jsonify({
                "error": "Invalid file path"
            }), 403

        if not file_path.is_file():
            return jsonify({
                "error": "File not found"
            }), 404

        return send_file(
            file_path,
            as_attachment=True
        )

    # --------------------------------------
    # AWS: Amazon S3
    # --------------------------------------
    # AWS 인증 키를 코드에 작성하지 않음
    # ECS Task Role의 IAM 권한을 사용
    s3 = boto3.client("s3")

    key = (
        f"{S3_PREFIX}/{object_key}"
        if S3_PREFIX else object_key
    )

    try:
        obj = s3.get_object(
            Bucket=S3_BUCKET,
            Key=key
        )

        # 실습용 첨부 파일 크기 제한
        with closing(obj["Body"]) as body:
            if obj["ContentLength"] > 10 * 1024 * 1024:
                return jsonify({
                    "error": "File too large"
                }), 413

            content = body.read()

        response = Response(
            content,
            mimetype="application/octet-stream"
        )

        response.headers.set(
            "Content-Disposition",
            "attachment",
            filename=Path(object_key).name
        )

        return response

    except ClientError as exc:

        error_code = exc.response["Error"]["Code"]

        if error_code in ("NoSuchKey", "404"):
            return jsonify({
                "error": "File not found"
            }), 404

        raise


# ==========================================
# 예외 처리
# ==========================================

@app.errorhandler(psycopg2.Error)
def handle_database_error(error):

    logger.exception("Database operation failed")

    return jsonify({
        "error": "Database operation failed"
    }), 503


@app.errorhandler(ClientError)
def handle_storage_error(error):

    logger.exception("Storage operation failed")

    return jsonify({
        "error": "Storage operation failed"
    }), 503


@app.errorhandler(500)
def handle_internal_error(error):

    logger.error("Internal server error: %s", error)

    return jsonify({
        "error": "Internal server error"
    }), 500
