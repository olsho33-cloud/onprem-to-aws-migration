-- 고객 정보 테이블
CREATE TABLE customers (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(255) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 상품 정보 테이블
CREATE TABLE products (
    id BIGSERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price NUMERIC(12, 2) NOT NULL CHECK (price >= 0),
    stock INTEGER NOT NULL CHECK (stock >= 0)
);

-- 주문 정보 테이블
CREATE TABLE orders (
    id BIGSERIAL PRIMARY KEY,

    -- customers 테이블의 id를 참조
    customer_id BIGINT NOT NULL REFERENCES customers(id),

    status VARCHAR(20) NOT NULL CHECK (
        status IN ('PENDING', 'PAID', 'SHIPPED', 'CANCELLED')
    ),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 주문 상세 정보 테이블
CREATE TABLE order_items (
    id BIGSERIAL PRIMARY KEY,

    -- orders 테이블의 id를 참조
    order_id BIGINT NOT NULL REFERENCES orders(id),

    -- products 테이블의 id를 참조
    product_id BIGINT NOT NULL REFERENCES products(id),

    quantity INTEGER NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0)
);

-- 첨부 파일 메타데이터
CREATE TABLE attachments (
    id BIGSERIAL PRIMARY KEY,

    -- 해당 첨부 파일이 속한 주문을 참조
    order_id BIGINT NOT NULL REFERENCES orders(id),

    -- 로컬 파일명 또는 이전 후 S3 객체 키
    object_key TEXT NOT NULL UNIQUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 외래 키 조회 성능 개선
CREATE INDEX idx_orders_customer_id
    ON orders(customer_id);

CREATE INDEX idx_order_items_order_id
    ON order_items(order_id);

CREATE INDEX idx_order_items_product_id
    ON order_items(product_id);

CREATE INDEX idx_attachments_order_id
    ON attachments(order_id);

-- 테스트 고객 100명 생성
INSERT INTO customers (name, email)
SELECT
    'Customer ' || n,
    'customer' || n || '@example.com'
FROM generate_series(1, 100) AS n;

-- 테스트 상품 50개 생성
INSERT INTO products (name, price, stock)
SELECT
    'Product ' || n,
    n * 1000,
    100 + n
FROM generate_series(1, 50) AS n;

-- 테스트 주문 1,000건 생성
INSERT INTO orders (customer_id, status)
SELECT
    ((n - 1) % 100) + 1,
    CASE n % 4
        WHEN 0 THEN 'PENDING'
        WHEN 1 THEN 'PAID'
        WHEN 2 THEN 'SHIPPED'
        ELSE 'CANCELLED'
    END
FROM generate_series(1, 1000) AS n;

-- 주문별 상세 정보 생성
INSERT INTO order_items (
    order_id,
    product_id,
    quantity,
    unit_price
)
SELECT
    o.id,
    p.id,
    1 + (o.id % 3),
    p.price
FROM orders o
JOIN products p
    ON p.id = ((o.id - 1) % 50) + 1;

-- 첨부 파일 메타데이터 100건 생성
INSERT INTO attachments (order_id, object_key)
SELECT
    n,
    'invoice-' || n || '.txt'
FROM generate_series(1, 100) AS n;
