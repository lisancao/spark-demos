-- Gold: revenue and order count per UTC day, from placed orders (the run sets
-- spark.sql.session.timeZone=UTC). The aggregation is in SQL: grouped aggregations in Python
-- pipeline functions have an open bug, and SQL files don't go through that path. Gold is a
-- materialized view because a streaming table that reads a materialized view from the same
-- pipeline duplicates rows on every run (SPARK-62025).
CREATE MATERIALIZED VIEW gold_daily_revenue AS
SELECT CAST(ordered_at AS DATE) AS day,
       COUNT(*)                 AS orders,
       SUM(amount)              AS revenue
FROM silver_orders
WHERE status = 'placed'
GROUP BY CAST(ordered_at AS DATE);
