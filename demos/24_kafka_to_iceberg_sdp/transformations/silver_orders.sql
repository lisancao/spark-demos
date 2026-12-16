-- Silver: parsed, typed, without test orders, and with replayed messages removed.
-- The producer delivers at least once, so the same order can arrive twice; the parsed rows
-- are identical, and SELECT DISTINCT keeps one. It is a materialized view, not a streaming
-- table: a streaming read of an Iceberg table is not part of this demo.
CREATE MATERIALIZED VIEW silver_orders AS
SELECT DISTINCT
       o.order_id,
       o.customer_id,
       CAST(o.amount AS DECIMAL(10, 2)) AS amount,
       o.status,
       o.ordered_at
FROM (
  SELECT from_json(payload,
                   'order_id STRING, customer_id STRING, amount DECIMAL(10,2), status STRING, ordered_at TIMESTAMP') AS o
  FROM bronze_orders
)
WHERE o.status <> 'test';
