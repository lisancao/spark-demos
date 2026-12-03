-- SQL: a scalar function and a table function, both inlined by the optimizer.
-- Run with: spark-sql -i sql/orders.sql -f sql/udfs.sql  (or paste into any Spark SQL session)
SET spark.sql.cli.print.header=true;

CREATE OR REPLACE TEMPORARY FUNCTION slug(s STRING) RETURNS STRING
RETURN lower(regexp_replace(trim(s), '[^A-Za-z]+', '-'));

SELECT order_id, slug(regexp_extract(items, '^\\d+x([^;]*)', 1)) AS slug
FROM orders ORDER BY order_id;

CREATE OR REPLACE TEMPORARY FUNCTION line_items(items STRING)
RETURNS TABLE (qty INT, dish STRING)
RETURN SELECT CAST(regexp_extract(part, '(\\d+)x', 1) AS INT),
              regexp_replace(trim(regexp_extract(part, '\\d+x(.*)', 1)), ' +', ' ')
       FROM (SELECT explode(split(items, ';')) AS part);

SELECT o.order_id, li.qty, li.dish
FROM orders o, LATERAL line_items(o.items) li
ORDER BY o.order_id;

-- No SQL aggregate functions: CREATE FUNCTION ... RETURN makes scalar and table functions only.
SELECT customer, round(exp(avg(ln(total))), 2) AS geomean
FROM orders GROUP BY customer ORDER BY customer;
