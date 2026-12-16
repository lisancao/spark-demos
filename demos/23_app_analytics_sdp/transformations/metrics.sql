-- The metric tables a dashboard reads. They are in SQL: grouped aggregations in Python
-- pipeline functions have an open bug, and SQL files don't go through that path.
-- Every table keeps account_id, so a multi-tenant dashboard can filter by customer.

-- Distinct users per account per UTC day (the run sets spark.sql.session.timeZone=UTC).
CREATE MATERIALIZED VIEW daily_active_users AS
SELECT account_id,
       CAST(occurred_at AS DATE) AS day,
       COUNT(DISTINCT user_id)   AS active_users
FROM bronze_events
GROUP BY account_id, CAST(occurred_at AS DATE);

-- Monthly recurring revenue per account, from active subscriptions only.
CREATE MATERIALIZED VIEW revenue_by_account AS
SELECT a.account_id,
       a.account_name,
       a.plan,
       SUM(s.monthly_amount) AS mrr,
       COUNT(*)              AS active_subscriptions
FROM bronze_subscriptions s
JOIN bronze_accounts a ON s.account_id = a.account_id
WHERE s.status = 'active'
GROUP BY a.account_id, a.account_name, a.plan;
