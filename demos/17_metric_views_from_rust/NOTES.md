# Notes: verified runs

Three consecutive runs of `./verify.sh` on 2026-11-17 against the compose server (Spark 4.2.0), with
`UC_URL` pointing at a Unity Catalog OSS 0.4.1 server on the same machine. Every run: 7 PASS, 0 FAIL.
Times are single warm runs on one machine (no network between client and server), not a benchmark.

| measure | value |
|---|---|
| MEASURE(total_sessions), month | 79000 |
| MEASURE(converted_sessions), month | 7295 |
| MEASURE(conversion_rate), month | 0.092342 |
| MEASURE(active_users), month | 9994 |
| mean of the 150 region x day conversion rates (Polars) | 0.242327 |
| sum of the 150 region x day active users (Polars) | 69420 |
| region x day grain over Connect | 150 rows, 10.4 KiB Arrow IPC, 323 / 294 / 303 ms |
| raw session rows over Connect | 79000 rows, 2894.2 KiB Arrow IPC, 77 / 70 / 77 ms |
| raw rows vs grain, bytes | 279x |

The grain query is slower than the raw pull here because Spark computes `COUNT(DISTINCT)` and the
grouping server-side and the data is small and local; the raw pull moves 279x the bytes. On a real
network and a real table the bytes would dominate, but that was not measured.

## Full output of the last run

```
Spark 4.2.0 at sc://localhost:15017
DuckDB v2.0.0  polars 0.55.2

== 1. Register the metric view in Spark's catalog (from the YAML file, once)
+------------------+---------+-------+
|          col_name|data_type|comment|
+------------------+---------+-------+
|            region|   string|   NULL|
|      session_date|   string|   NULL|
|    total_sessions|   bigint|   NULL|
|converted_sessions|   bigint|   NULL|
|   conversion_rate|   double|   NULL|
|      active_users|   bigint|   NULL|
+------------------+---------+-------+

  Type: METRIC_VIEW
  Language: YAML

== 2. MEASURE() over Connect, as Arrow, into Polars
The whole month
shape: (1, 4)
┌──────────┬───────────┬─────────────────┬──────────────┐
│ sessions ┆ converted ┆ conversion_rate ┆ active_users │
│ ---      ┆ ---       ┆ ---             ┆ ---          │
│ i64      ┆ i64       ┆ f64             ┆ i64          │
╞══════════╪═══════════╪═════════════════╪══════════════╡
│ 79000    ┆ 7295      ┆ 0.092342        ┆ 9994         │
└──────────┴───────────┴─────────────────┴──────────────┘
By region
shape: (5, 5)
┌──────────┬──────────┬───────────┬─────────────────┬──────────────┐
│ region   ┆ sessions ┆ converted ┆ conversion_rate ┆ active_users │
│ ---      ┆ ---      ┆ ---       ┆ ---             ┆ ---          │
│ str      ┆ i64      ┆ i64       ┆ f64             ┆ i64          │
╞══════════╪══════════╪═══════════╪═════════════════╪══════════════╡
│ metro    ┆ 50000    ┆ 3937      ┆ 0.07874         ┆ 6370         │
│ urban    ┆ 20000    ┆ 1979      ┆ 0.09895         ┆ 2519         │
│ suburban ┆ 8000     ┆ 974       ┆ 0.12175         ┆ 974          │
│ rural    ┆ 800      ┆ 302       ┆ 0.3775          ┆ 99           │
│ remote   ┆ 200      ┆ 103       ┆ 0.515           ┆ 32           │
└──────────┴──────────┴───────────┴─────────────────┴──────────────┘

== 3. One grain (region x day) in Polars: slice it, then roll it up
  150 rows, 10.4 KiB of Arrow IPC, 303 ms
Metro's three worst days (Polars)
shape: (3, 3)
┌──────────────┬──────────┬─────────────────┐
│ session_date ┆ sessions ┆ conversion_rate │
│ ---          ┆ ---      ┆ ---             │
│ str          ┆ i64      ┆ f64             │
╞══════════════╪══════════╪═════════════════╡
│ 2026-06-17   ┆ 1584     ┆ 0.065025        │
│ 2026-06-16   ┆ 1687     ┆ 0.067576        │
│ 2026-06-02   ┆ 1664     ┆ 0.067909        │
└──────────────┴──────────┴─────────────────┘
  PASS  Polars slice == Spark's own query for the same days: 3 days, same order and rates
Rolled up in Polars
shape: (1, 5)
┌──────────┬───────────┬─────────────────┬───────────────┬─────────────────────┐
│ sessions ┆ converted ┆ rate_from_parts ┆ mean_of_rates ┆ summed_active_users │
│ ---      ┆ ---       ┆ ---             ┆ ---           ┆ ---                 │
│ i64      ┆ i64       ┆ f64             ┆ f64           ┆ i64                 │
╞══════════╪═══════════╪═════════════════╪═══════════════╪═════════════════════╡
│ 79000    ┆ 7295      ┆ 0.092342        ┆ 0.242327      ┆ 69420               │
└──────────┴───────────┴─────────────────┴───────────────┴─────────────────────┘
  PASS  sum(sessions) == MEASURE(total_sessions): 79000
  PASS  sum(converted) == MEASURE(converted_sessions): 7295
  PASS  sum(converted) / sum(sessions) == MEASURE(conversion_rate): 0.0923
  DIFFERS  mean of the region-day rates: 0.2423 (Spark: 0.0923)
  DIFFERS  sum of region-day active users: 69420 (Spark: 9994)

== 4. The other way: pull the raw rows and rewrite the measures in Polars
  79000 rows, 2894.2 KiB of Arrow IPC, 77 ms
shape: (1, 3)
┌──────────┬─────────────────┬──────────────┐
│ sessions ┆ conversion_rate ┆ active_users │
│ ---      ┆ ---             ┆ ---          │
│ i64      ┆ f64             ┆ i64          │
╞══════════╪═════════════════╪══════════════╡
│ 79000    ┆ 0.092342        ┆ 9994         │
└──────────┴─────────────────┴──────────────┘
  PASS  Polars rate from raw rows == MEASURE(conversion_rate): 0.0923
  PASS  Polars n_unique(user_id) == MEASURE(active_users): 9994
  raw rows: 279x the bytes of the region x day grain

== 5. DuckDB: Spark's measures joined to data only this process has
+----------+---------+-----------+--------------+----------------------+-----------------------+
| region   | spend   | converted | active_users | spend_per_conversion | spend_per_active_user |
+----------+---------+-----------+--------------+----------------------+-----------------------+
| remote   | 400.0   | 103       | 32           | 3.88                 | 12.5                  |
| urban    | 6500.0  | 1979      | 2519         | 3.28                 | 2.58                  |
| suburban | 3000.0  | 974       | 974          | 3.08                 | 3.08                  |
| metro    | 12000.0 | 3937      | 6370         | 3.05                 | 1.88                  |
| rural    | 900.0   | 302       | 99           | 2.98                 | 9.09                  |
+----------+---------+-----------+--------------+----------------------+-----------------------+
  PASS  DuckDB sum(converted) == MEASURE(converted_sessions): 7295

== 6. What DuckDB and Polars see of a catalog on their own
  DuckDB: INSTALL/LOAD iceberg: ok
  DuckDB: INSTALL/LOAD uc_catalog: ok
+----------------+--------+-----------+
| extension_name | loaded | installed |
+----------------+--------+-----------+
| avro           | true   | true      |
| core_functions | true   | true      |
| iceberg        | true   | true      |
| parquet        | true   | true      |
| unity_catalog  | true   | true      |
+----------------+--------+-----------+
  DuckDB ATTACH 'unity' (TYPE UC_CATALOG): ok
  DuckDB SELECT count(*) FROM uc.default.numbers: Catalog Error: Table 'numbers' is registered in Unity Catalog at 'file:///home/unitycatalog/etc/data/external/unity/default/tables/numbers', but no Delta table was found there
  Polars (Unity Catalog at http://localhost:8081): catalog unity
    unity.default.marksheet: Managed, Some(Delta), 3 columns, location file:///home/unitycatalog/etc/data/managed/unity/default/tables/marksheet
    unity.default.marksheet_uniform: External, Some(Delta), 3 columns, location file:///tmp/marksheet_uniform
    unity.default.numbers: External, Some(Delta), 2 columns, location file:///home/unitycatalog/etc/data/external/unity/default/tables/numbers
    unity.default.user_countries: External, Some(Delta), 3 columns, location file:///home/unitycatalog/etc/data/external/unity/default/tables/user_countries

checks: 7 PASS, 0 FAIL
```

## Swift client run

Run on 2026-11-23 against the same registered view and Spark 4.2.0 server, using Apache Spark
Connect for Swift at revision `8f5014348186d37529f1e577b71a2a313f051edc` in `swift:6.4`:

```text
Swift client -> Spark 4.2.0
+--------+---------+-------------------+------------+
|sessions|converted|    conversion_rate|active_users|
+--------+---------+-------------------+------------+
|   79000|     7295|0.09234177215189873|        9994|
+--------+---------+-------------------+------------+

PASS Swift MEASURE() == Rust/Python/JDBC/dashboard/agent: 79000, 7295, 0.09234177215189873, 9994
```

The Swift client's README names Spark 4.3.0 as its requirement. This specific SQL and result path
worked against 4.2.0; the run does not establish broader 4.2 compatibility for the client.
