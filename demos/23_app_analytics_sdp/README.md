# Demo 23: analytics for an app with Apache Spark Declarative Pipelines and Apache Iceberg

> Tested on Apache Spark 4.1.4 with the Apache Iceberg 1.12.0 runtime (`iceberg-spark-runtime-4.1_2.13:1.12.0`) and PyIceberg 0.12.0, on 2026-12-16 ([NOTES.md](NOTES.md)). Spark 4.2 and 4.3 have no released Iceberg runtime yet ([Compatibility](#-compatibility)).

Keep the app's Postgres for the app and build analytics on a copy. This demo is one Apache Spark Declarative Pipelines (SDP) project that snapshots two Postgres tables over JDBC, streams app events from Kafka, and builds two metric tables (daily active users and monthly recurring revenue per account) as Apache Iceberg tables behind an Iceberg REST catalog. Any engine that reads Iceberg can then serve a dashboard. The demo reads the results back with PyIceberg, without Spark.

Every run checks itself. `bin/generate.py` makes the source data from a fixed seed and computes the expected metrics in plain Python. After the pipeline runs, `bin/read_back.py` reads each Iceberg table and fails unless every row count and every metric value matches. Two clean runs in a row matched all 164 daily-active-user rows and all 15 revenue rows ([NOTES.md](NOTES.md)).

```
App Postgres (read replica) ──JDBC snapshot──► bronze_accounts, bronze_subscriptions   (materialized views)
App events ──► Kafka ──────────────stream────► bronze_events                          (streaming table)
                                                   │
                                                   ▼
                               daily_active_users, revenue_by_account               (materialized views, SQL)
                                                   │
                                        Iceberg REST catalog  ──►  PyIceberg, Spark SQL, Trino, DuckDB, BI tools
```

## 🚀 Run it

You need Docker with Compose v2, Java 17 or 21, [`uv`](https://docs.astral.sh/uv/), and a free port 15002: the local Spark Connect client that `spark-pipelines` starts always uses `sc://localhost:15002`. The checkout path has limits ([Notes on the run](#notes-on-the-run)). Run from this folder:

```bash
bin/setup.sh        # .venv with PySpark (pipelines extra) and PyIceberg
bin/fetch_jars.sh   # Iceberg, Kafka connector and Postgres JDBC jars into jars/, SHA-1 checked
bin/demo.sh         # data -> services -> load -> dry-run -> run -> read back
```

`bin/demo.sh` deletes `data/` and restarts the services first, so each run starts clean. A passing run ends like this:

```
Flow lake.app.daily_active_users has COMPLETED.
Run is COMPLETED.
ok   daily_active_users     all 164 rows match the Python recompute
ok   revenue_by_account     all 15 rows match the Python recompute
top MRR: Account 04 (business) 249.49; Account 15 (business) 224.00; Account 16 (business) 224.00
total MRR: 2038.93
read-back passed
```

Without Docker, `bin/demo.sh local` starts the same three services from a local PostgreSQL install (`/usr/lib/postgresql/*/bin`, or set `PGBIN`) and from released Kafka 4.0.0 and Iceberg 1.12.0 jars that Maven resolves (`lib/kafka/pom.xml`, `lib/rest/pom.xml`). For this path you need, in place of Docker, a PostgreSQL server install and Maven (`mvn`) on `PATH`, plus Java 17 or 21, `uv` and a free port 15002. Both ways use the same ports: Postgres 55432, Kafka 29392, REST catalog 8181.

## Step by step

These are the steps of the local path, from this folder. Steps 1 and 2 you run once by hand (setup and the jar download), and step 6 shows the SQL. `bin/demo.sh local` runs steps 3, 4, 5, 7 and 8, and step 9 when it exits. The step-by-step path has the same prerequisites as `bin/demo.sh local` (see above). Before step 3, set two variables in the shell that runs steps 3 to 8: `export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf`. Each GIF is that step from one recording, made from a fresh clone on a clean Linux machine ([film/storyboard.md](film/storyboard.md)).

### 1. Build the Python environment

```bash
bin/setup.sh
```

PySpark with the pipelines extra, and PyIceberg.

![Terminal recording of step 1. Build the Python environment](film/gifs/01-setup.gif)

### 2. Download the jars

```bash
bin/fetch_jars.sh
```

The Iceberg runtime, the Kafka connector and the Postgres JDBC driver, each checked against its published SHA-1.

![Terminal recording of step 2. Download the jars](film/gifs/02-jars.gif)

### 3. Make the app data and the expected metrics

```bash
.venv/bin/python bin/generate.py
```

24 accounts, 34 subscriptions and 2081 events from a fixed seed, and the metric values computed in plain Python.

![Terminal recording of step 3. Make the app data and the expected metrics](film/gifs/03-data.gif)

### 4. Start Postgres, Kafka and the Iceberg REST catalog

```bash
bin/services.sh local up
```

`bin/services.sh compose up` starts the same services with Docker. The first local start resolves the Kafka and REST catalog jars with Maven.

![Terminal recording of step 4. Start Postgres, Kafka and the Iceberg REST catalog](film/gifs/04-services.gif)

### 5. Send the app events to Kafka and create the namespace

```bash
.venv/bin/python bin/produce_events.py
.venv/bin/python bin/create_namespace.py
```

The first command sends 2081 events to the `app_events` topic and prints `{"produced": 2081, "topic": "app_events"}`. The second creates the `app` namespace in the REST catalog and prints `namespaces: [('app',)]`.

![Terminal recording of step 5. Send the app events to Kafka and create the namespace](film/gifs/05-events.gif)

### 6. Look at the metric views

The two metric tables are SQL materialized views in [`transformations/metrics.sql`](transformations/metrics.sql), shown here without the file's comments.

`daily_active_users` counts the distinct users of each account on each UTC day of the event stream (`bin/run.sh` sets `spark.sql.session.timeZone` to `UTC`):

```sql
CREATE MATERIALIZED VIEW daily_active_users AS
SELECT account_id,
       CAST(occurred_at AS DATE) AS day,
       COUNT(DISTINCT user_id)   AS active_users
FROM bronze_events
GROUP BY account_id, CAST(occurred_at AS DATE);
```

`revenue_by_account` adds up the monthly amounts of the active subscriptions of each account:

```sql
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
```

Both views read bronze tables, so SDP refreshes them after the bronze tables. The recording prints the file in the terminal.

![Terminal recording of step 6. Look at the metric views](film/gifs/06-code.gif)

### 7. Check the graph, then run the pipeline once

```bash
bin/run.sh
```

Every flow reports COMPLETED.

![Terminal recording of step 7. Check the graph, then run the pipeline once](film/gifs/07-run.gif)

### 8. Read every table back without Spark

```bash
.venv/bin/python bin/read_back.py
```

All 164 daily active user rows and all 15 revenue rows match the Python recompute.

![Terminal recording of step 8. Read every table back without Spark](film/gifs/08-readback.gif)

### 9. Stop the services

```bash
bin/services.sh local down
```

![Terminal recording of step 9. Stop the services](film/gifs/09-down.gif)

To run the steps again, follow the clean-rerun steps in [Workarounds for known issues](#workarounds-for-known-issues).

## How the pipeline is built

| File | Dataset | What it does |
|---|---|---|
| [`transformations/bronze_app.py`](transformations/bronze_app.py) | `bronze_accounts`, `bronze_subscriptions` | `@dp.materialized_view` over `spark.read.format("jdbc")`, with explicit casts |
| [`transformations/bronze_events.py`](transformations/bronze_events.py) | `bronze_events` | `@dp.table` streaming table over the `app_events` Kafka topic, JSON parsed with a fixed schema |
| [`transformations/metrics.sql`](transformations/metrics.sql) | `daily_active_users`, `revenue_by_account` | `CREATE MATERIALIZED VIEW ... GROUP BY` in SQL; every table keeps `account_id` |
| [`spark-pipeline.template.yml`](spark-pipeline.template.yml) | | pipeline name, storage, `catalog: lake`, `database: app`, the `transformations/**` glob |
| [`bin/run.sh`](bin/run.sh) | | `spark-pipelines dry-run`, then `spark-pipelines run` |

SDP infers the order from the table references: the two bronze snapshots and the event stream run first, then the metric views.

The pipeline reads the database through a read-only login (`conf/reader.sql`). In a real app, point `APP_DB_URL`, `APP_DB_USER` and `APP_DB_PASSWORD` at a read replica. A JDBC snapshot rereads the whole table on each run, so it suits small app tables. When the tables grow, change data capture (Debezium into Kafka, then SDP's Auto CDC) fits better. Auto CDC needs Spark 4.2 or later, so it doesn't work with this demo's Iceberg stack: Iceberg has no Spark 4.2 or 4.3 runtime yet. This demo doesn't cover that.

## Workarounds for known issues

The demo avoids each of these known issues in the released Spark versions. Each workaround is labeled at the line it affects.

| Issue | What the demo does |
|---|---|
| A rerun can refresh tables in the wrong order ([SPARK-62332](https://issues.apache.org/jira/browse/SPARK-62332), also filed as SPARK-60555). It is fixed for the upcoming Spark 4.4.0, which is not released yet, so every released version still has it. | `bin/demo.sh` deletes `data/` (warehouse and pipeline storage) and runs the pipeline once per clean environment. To run the step-by-step path again, run `bin/services.sh local down` (safe when nothing is running), delete `data/`, and start from step 3. Never run the pipeline again on the same tables. |
| Static settings in the pipeline spec can fail to apply at startup (SPARK-61825) | The catalog, jars and SQL extensions are not in `spark-pipeline.yml`. `bin/run.sh` writes them to a generated `data/conf/spark-defaults.conf`. |
| A first run can fail when the catalog has no current namespace (SPARK-62202) | `bin/create_namespace.py` creates `app` through the REST catalog before the first run. |
| A narrow integer column can be rejected by a wider Iceberg type on a later run (SPARK-62751) | Bronze casts Postgres `integer` to `bigint` and `numeric` to `decimal(10,2)`. |
| Grouped aggregations fail in Python pipeline functions (open P1) | The metric views are SQL. |
| In local mode, `spark-pipelines` starts its Spark Connect server in a second JVM that doesn't get `--jars` | The jars go in `spark-defaults.conf` (`spark.jars`), which every JVM reads. |
| `java.sql.DriverManager` can't find a JDBC driver loaded from `spark.jars` (`No suitable driver`) | The JDBC read sets `.option("driver", "org.postgresql.Driver")`. |

## Notes on the run

- Use a checkout path without spaces, commas, `#`, `?` or `%`. The scripts put the path into `file://` URIs and a comma-separated jar list.
- The first `bin/services.sh local up` (step 4) prints SLF4J warnings while Maven resolves the jars. They are harmless.
- `bin/produce_events.py` (step 5) prints Spark's startup log on stderr before its result line. `bin/demo.sh` and the recording of step 5 hide that log with `2>/dev/null`.

## 🚧 Compatibility

| Component | Version this demo runs | Notes |
|---|---|---|
| Apache Spark (`pyspark[pipelines]`) | 4.1.4 | The newest Spark that a released Iceberg runtime supports |
| Apache Iceberg Spark runtime | `iceberg-spark-runtime-4.1_2.13:1.12.0` | Iceberg 1.12.0 publishes runtimes for Spark up to 4.1, and none for Spark 4.2 or 4.3 |
| Iceberg REST catalog | `apache/iceberg-rest-fixture:1.10.1` (Compose), or `RESTCatalogServer` from the 1.12.0 jars (local) | A test fixture with a SQLite backend, not a production catalog |
| Postgres JDBC driver | 42.7.15 | |
| Kafka broker | 4.0.0 | Spark's Kafka connector uses kafka-clients 3.9.1 on Spark 4.1.4 |
| PyIceberg | 0.12.0 | Reads the tables back without Spark |

**Spark 4.2 and 4.3 have no released Iceberg runtime yet, and Spark 4.3.0 does not work with the 4.1 runtime.** With the Iceberg 1.12.0 runtime, the first catalog call fails with `IncompatibleClassChangeError: class org.apache.iceberg.spark.source.SparkView can not implement org.apache.spark.sql.connector.catalog.View, because it is not an interface`. Spark 4.3 changed that API, and Iceberg's source tree at 1.12.0 has modules for Spark up to 4.2 only. Once an Iceberg release publishes a Spark 4.3 runtime, set both `ICEBERG_VERSION` (to that release) and `ICEBERG_SPARK_RUNTIME` in [`versions.env`](versions.env), then run `SPARK_VERSION=4.3.0 bin/setup.sh` and `SPARK_VERSION=4.3.0 bin/fetch_jars.sh` again before `bin/demo.sh`. For a Spark 4.2 runtime, also add a `4.2.*` case with that release's Kafka connector versions to `bin/fetch_jars.sh`.

## What this design leaves to you

- **Serving:** SDP builds and refreshes the tables. It does not serve dashboard queries. Point Metabase, Superset or another BI tool at an engine that reads the Iceberg REST catalog. This demo checks only the PyIceberg read path.
- **Scheduling:** SDP has no scheduler. Each refresh is one `spark-pipelines run`. Because of SPARK-62332, this demo doesn't show recurring runs.
- **Other sources:** Spark reads JDBC and Kafka directly. SaaS sources such as a CRM need a connector, for example Airbyte or dlt landing data in Iceberg first. dbt models can also run on the same Iceberg tables.

## 🧪 Verification

[`.github/workflows/demo-23-app-analytics-sdp.yml`](../../.github/workflows/demo-23-app-analytics-sdp.yml) runs `bin/demo.sh` twice from a clean state, once with Compose and once with local services, and fails if `bin/read_back.py` finds any difference. [NOTES.md](NOTES.md) records the environment and the output of the runs.
