-- Fulfillment & Shipment Ledger Schema and Seed (MySQL 8.4 InnoDB)
-- Database: fulfillment_db

CREATE DATABASE IF NOT EXISTS fulfillment_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

USE fulfillment_db;

-- Grant full operational and diagnostic visibility to ops_admin
GRANT PROCESS, SELECT ON *.* TO 'ops_admin'@'%';
GRANT ALL PRIVILEGES ON fulfillment_db.* TO 'ops_admin'@'%';
FLUSH PRIVILEGES;

DROP TABLE IF EXISTS shipments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;

CREATE TABLE orders (
    order_id       CHAR(36)     NOT NULL,
    customer_id    INT          NOT NULL,
    warehouse_id   SMALLINT     NOT NULL,
    status         VARCHAR(20)  NOT NULL,
    priority_score TINYINT      NOT NULL DEFAULT 1,
    total_cents    INT          NOT NULL,
    created_at     DATETIME     NOT NULL,
    updated_at     DATETIME     NOT NULL,
    PRIMARY KEY (order_id),
    KEY idx_orders_status_warehouse (status, warehouse_id),
    KEY idx_orders_created_at (created_at),
    KEY idx_orders_customer (customer_id),
    KEY idx_orders_customer_dup (customer_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE order_items (
    item_id          BIGINT      NOT NULL AUTO_INCREMENT,
    order_id         CHAR(36)    NOT NULL,
    sku_code         VARCHAR(24) NOT NULL,
    quantity         SMALLINT    NOT NULL,
    unit_price_cents INT         NOT NULL,
    warehouse_bin    VARCHAR(16) NOT NULL,
    PRIMARY KEY (item_id),
    KEY idx_items_order_id (order_id),
    KEY idx_items_order_sku (order_id, sku_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE shipments (
    shipment_id     BIGINT      NOT NULL AUTO_INCREMENT,
    order_id        CHAR(36)    NOT NULL,
    carrier_code    VARCHAR(16) NOT NULL,
    tracking_number VARCHAR(32) NOT NULL,
    shipped_at      DATETIME    NOT NULL,
    delivery_status VARCHAR(20) NOT NULL,
    PRIMARY KEY (shipment_id),
    KEY idx_shipments_order (order_id),
    KEY idx_shipments_tracking (tracking_number)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Deterministic multi-warehouse dataset:
-- 120,000 orders, 240,000 order_items, 120,000 shipments
SET SESSION cte_max_recursion_depth = 150000;

INSERT INTO orders (
    order_id, customer_id, warehouse_id, status,
    priority_score, total_cents, created_at, updated_at
)
WITH RECURSIVE seq(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 120000
)
SELECT
    CONCAT(
        LPAD(HEX((n * 2654435761) MOD 4294967295), 8, '0'), '-',
        LPAD(HEX((n * 40503) MOD 65535), 4, '0'), '-',
        '4', LPAD(HEX((n * 12289) MOD 4095), 3, '0'), '-',
        'a', LPAD(HEX((n * 24571) MOD 4095), 3, '0'), '-',
        LPAD(HEX(n * 104729), 12, '0')
    ) AS order_id,
    1 + ((n * 17) MOD 25000) AS customer_id,
    1 + (n MOD 8) AS warehouse_id,
    CASE (n MOD 10)
        WHEN 0 THEN 'PACKING'
        WHEN 1 THEN 'PACKING'
        WHEN 2 THEN 'PICKING'
        WHEN 3 THEN 'HOLD'
        ELSE 'SHIPPED'
    END AS status,
    1 + (n MOD 5) AS priority_score,
    1500 + ((n * 97) MOD 48500) AS total_cents,
    TIMESTAMPADD(MINUTE, (n MOD 43200), '2026-11-01 00:00:00') AS created_at,
    TIMESTAMPADD(MINUTE, (n MOD 43200) + 15, '2026-11-01 00:00:00') AS updated_at
FROM seq;

INSERT INTO order_items (order_id, sku_code, quantity, unit_price_cents, warehouse_bin)
SELECT
    order_id,
    CONCAT('SKU-', LPAD(1 + (CRC32(order_id) MOD 5000), 5, '0')),
    1 + (CRC32(order_id) MOD 4),
    750 + (CRC32(order_id) MOD 12000),
    CONCAT('BIN-', CHAR(65 + (warehouse_id MOD 6)), '-', LPAD(1 + (CRC32(order_id) MOD 99), 2, '0'))
FROM orders;

INSERT INTO order_items (order_id, sku_code, quantity, unit_price_cents, warehouse_bin)
SELECT
    order_id,
    CONCAT('SKU-', LPAD(5001 + (CRC32(CONCAT(order_id, '-2')) MOD 5000), 5, '0')),
    1 + (CRC32(CONCAT(order_id, '-2')) MOD 3),
    900 + (CRC32(CONCAT(order_id, '-2')) MOD 9500),
    CONCAT('BIN-', CHAR(65 + ((warehouse_id + 1) MOD 6)), '-', LPAD(1 + (CRC32(CONCAT(order_id, '-2')) MOD 99), 2, '0'))
FROM orders;

INSERT INTO shipments (order_id, carrier_code, tracking_number, shipped_at, delivery_status)
WITH RECURSIVE seq(n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 120000
)
SELECT
    CONCAT(
        LPAD(HEX((n * 2654435761) MOD 4294967295), 8, '0'), '-',
        LPAD(HEX((n * 40503) MOD 65535), 4, '0'), '-',
        '4', LPAD(HEX((n * 12289) MOD 4095), 3, '0'), '-',
        'a', LPAD(HEX((n * 24571) MOD 4095), 3, '0'), '-',
        LPAD(HEX(n * 104729), 12, '0')
    ) AS order_id,
    CASE (n MOD 4)
        WHEN 0 THEN 'UPS'
        WHEN 1 THEN 'FEDEX'
        WHEN 2 THEN 'DHL'
        ELSE 'USPS'
    END AS carrier_code,
    CAST(900000000 + n AS CHAR(32)) AS tracking_number,
    TIMESTAMPADD(MINUTE, (n MOD 43200) + 45, '2026-11-01 00:00:00') AS shipped_at,
    CASE (n MOD 5)
        WHEN 0 THEN 'IN_TRANSIT'
        WHEN 1 THEN 'OUT_FOR_DELIVERY'
        ELSE 'DELIVERED'
    END AS delivery_status
FROM seq;

ANALYZE TABLE orders, order_items, shipments;
