-- 시간대 차이로 인한 체크섬 불일치 방지
SET TIME ZONE 'UTC';

-- 검증 작업 중 데이터 변경의 영향을 줄이기 위해
-- 동일한 데이터베이스 스냅샷에서 조회
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

-- ==========================================
-- 1. 테이블별 데이터 개수
-- ==========================================

SELECT 'customers_count', COUNT(*) FROM customers
UNION ALL
SELECT 'products_count', COUNT(*) FROM products
UNION ALL
SELECT 'orders_count', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items_count', COUNT(*) FROM order_items
UNION ALL
SELECT 'attachments_count', COUNT(*) FROM attachments;

-- ==========================================
-- 2. 테이블별 데이터 체크섬
-- ==========================================

-- id 순서로 정렬하여 동일한 데이터가
-- 동일한 체크섬을 생성하도록 구성

SELECT
    'customers_checksum',
    md5(COALESCE(
        string_agg(row_to_json(t)::text, '' ORDER BY t.id),
        ''
    ))
FROM customers t;

SELECT
    'products_checksum',
    md5(COALESCE(
        string_agg(row_to_json(t)::text, '' ORDER BY t.id),
        ''
    ))
FROM products t;

SELECT
    'orders_checksum',
    md5(COALESCE(
        string_agg(row_to_json(t)::text, '' ORDER BY t.id),
        ''
    ))
FROM orders t;

SELECT
    'order_items_checksum',
    md5(COALESCE(
        string_agg(row_to_json(t)::text, '' ORDER BY t.id),
        ''
    ))
FROM order_items t;

SELECT
    'attachments_checksum',
    md5(COALESCE(
        string_agg(row_to_json(t)::text, '' ORDER BY t.id),
        ''
    ))
FROM attachments t;

-- ==========================================
-- 3. 외래 키 무결성 확인
-- ==========================================

-- 존재하지 않는 고객을 참조하는 주문 확인
SELECT 'orphan_orders', COUNT(*)
FROM orders o
LEFT JOIN customers c ON o.customer_id = c.id
WHERE c.id IS NULL;

-- 존재하지 않는 주문을 참조하는 주문 상세 확인
SELECT 'orphan_order_items', COUNT(*)
FROM order_items i
LEFT JOIN orders o ON i.order_id = o.id
WHERE o.id IS NULL;

-- 존재하지 않는 상품을 참조하는 주문 상세 확인
SELECT 'orphan_products', COUNT(*)
FROM order_items i
LEFT JOIN products p ON i.product_id = p.id
WHERE p.id IS NULL;

-- 존재하지 않는 주문을 참조하는 첨부 파일 확인
SELECT 'orphan_attachments', COUNT(*)
FROM attachments a
LEFT JOIN orders o ON a.order_id = o.id
WHERE o.id IS NULL;

-- ==========================================
-- 4. 비즈니스 데이터 검증
-- ==========================================

SELECT
    'total_order_amount',
    COALESCE(SUM(quantity * unit_price), 0)
FROM order_items;

SELECT
    'total_product_stock',
    COALESCE(SUM(stock), 0)
FROM products;

-- 주문 상태별 개수
SELECT
    'order_status_' || status,
    COUNT(*)
FROM orders
GROUP BY status
ORDER BY status;

-- ==========================================
-- 5. 시퀀스 상태 검증
-- ==========================================

SELECT 'customers_sequence', last_value, is_called
FROM customers_id_seq;

SELECT 'products_sequence', last_value, is_called
FROM products_id_seq;

SELECT 'orders_sequence', last_value, is_called
FROM orders_id_seq;

SELECT 'order_items_sequence', last_value, is_called
FROM order_items_id_seq;

SELECT 'attachments_sequence', last_value, is_called
FROM attachments_id_seq;

COMMIT;
