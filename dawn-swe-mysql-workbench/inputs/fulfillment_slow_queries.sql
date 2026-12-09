-- Production Dispatch & Tracking API Queries
-- Target database: fulfillment_db (MySQL 8.4 InnoDB)
-- Production SLA: < 25 ms p99 execution latency per API endpoint

USE fulfillment_db;

-- Query 1: Warehouse Dispatch Queue (top 50 packing orders for a given day)
SELECT order_id, customer_id, priority_score, total_cents, created_at
FROM orders
WHERE warehouse_id = 4
  AND status = 'PACKING'
  AND DATE(created_at) = '2026-11-15'
ORDER BY priority_score DESC, created_at ASC
LIMIT 50;

-- Query 2: Shipment Tracking Portal Lookup
SELECT s.shipment_id, s.order_id, s.carrier_code, s.tracking_number, s.delivery_status, o.warehouse_id
FROM shipments s
JOIN orders o ON o.order_id = s.order_id
WHERE s.tracking_number = 900084512;

-- Query 3: Warehouse Daily Fulfillment Revenue Summary
SELECT
    o.warehouse_id,
    COUNT(DISTINCT o.order_id) AS order_count,
    SUM(oi.quantity * oi.unit_price_cents) AS gross_item_cents
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.warehouse_id = 4
  AND o.status = 'SHIPPED'
  AND o.created_at >= '2026-11-10 00:00:00'
  AND o.created_at < '2026-11-17 00:00:00'
GROUP BY o.warehouse_id;

-- Query 4: Operations Portal Order History Page 301
SELECT order_id, customer_id, status, priority_score, total_cents, created_at
FROM orders
WHERE warehouse_id = 4
  AND status = 'SHIPPED'
ORDER BY created_at DESC, order_id DESC
LIMIT 50 OFFSET 7500;
