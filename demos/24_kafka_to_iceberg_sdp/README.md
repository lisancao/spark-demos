# Demo 24: ETL on Apache Iceberg with Apache Spark Declarative Pipelines (SDP), from Kafka to gold

> Tested with Apache Spark 4.1.4, the Apache Iceberg Spark runtime `iceberg-spark-runtime-4.1_2.13:1.12.0`, PyIceberg 0.12.0 and DuckDB 2.0.1, on Linux x86_64. Iceberg has no runtime for Spark 4.2 or 4.3 yet ([Compatibility](#-compatibility)).

Ingest order events from Kafka into a bronze Apache Iceberg table, clean them into silver, and build a gold revenue table, all as one Apache Spark Declarative Pipelines (SDP) project. The tables live in MinIO (S3-compatible storage) behind an Iceberg REST catalog, so engines other than Spark can read them. The demo proves that: PyIceberg reads every table back without Spark, and DuckDB queries the gold table from PyIceberg's scan.

Every run checks itself. `bin/generate.py` makes 1,200 orders from a fixed seed, including 61 test orders and 48 messages that the producer sends twice, and computes the expected gold table in plain Python. After the pipeline runs, `bin/read_back.py` reads each Iceberg table from MinIO and fails unless the row count of every table, every row of the gold table and the DuckDB revenue total match. Two clean runs in a row matched all 7 days ([NOTES.md](NOTES.md)).

```
Kafka topic "orders" ──stream──► bronze_orders        streaming table, Python: every message, raw
                                     │
                                     ▼
                                 silver_orders        materialized view, SQL: parsed, typed,
                                     │                no test orders, replays removed
                                     ▼
                                 gold_daily_revenue   materialized view, SQL: orders and revenue per day
                                     │
                 Iceberg REST catalog + MinIO  ──►  PyIceberg and DuckDB, checked on every run
```

## 🚀 Run it

You need Docker with Compose v2, Java 17 or 21, [`uv`](https://docs.astral.sh/uv/), and port 15002 free (`spark-pipelines` starts its Spark Connect server there). `bin/setup.sh` builds the Python environment, `bin/fetch_jars.sh` downloads and checks the jars, and `bin/demo.sh` runs every step below in order. Run from this folder:

```bash
bin/setup.sh
bin/fetch_jars.sh
bin/demo.sh
```

`bin/demo.sh` checks its argument first: `--help`, an unknown mode or a second argument prints the usage and changes nothing. Then it stops any services this demo started, in either mode, and deletes `data/`, so each run starts clean. A passing run prints one `ok` line per check and ends with `read-back passed` (other output cut):

```
ok   bronze_orders       rows=1248 (expected 1248)
ok   silver_orders       rows=1139 (expected 1139)
ok   gold_daily_revenue  rows=7 (expected 7)
ok   gold_daily_revenue  all 7 days match the Python recompute
ok   DuckDB total revenue 128032.72 (expected 128032.72)
read-back passed
```

Without Docker, `bin/demo.sh local` starts the same three services on the same ports (Kafka 29392, MinIO 9000, REST catalog 8181). It also needs **Go 1.24 or later** and **Maven 3.8 or later**: it builds MinIO from source with `go install`, and runs released Kafka 4.0.0 and Iceberg 1.12.0 jars that Maven resolves (`lib/kafka/pom.xml`, `lib/rest/pom.xml`). `bin/services.sh local up` stops with a message if `go`, `mvn` or `java` is missing.

Downloads come from PyPI, Maven Central and the Go module proxy. To use mirrors, set `UV_DEFAULT_INDEX` (Python), `MAVEN_REPO` (the jars in step 2), a mirror in `~/.m2/settings.xml` (Maven) and `GOPROXY` (Go).

## Step by step

Run the steps in order, from this folder. Steps 1 and 2 are what `bin/demo.sh` needs first. Steps 3, 4, 5, 8 and 9 are what `bin/demo.sh local` runs, and it does step 10 when it exits. Steps 6 and 7 show the pipeline code and run nothing. Each GIF is that step from one recording, made from a fresh clone on a clean Linux machine ([film/storyboard.md](film/storyboard.md)).

Before step 1, in the shell you use for the steps, run `export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf` from this folder. Spark then binds to localhost and reads the demo's log settings in `conf/`.

### 1. Build the Python environment

```bash
bin/setup.sh
```

PySpark with the pipelines extra, PyIceberg and DuckDB.

![Terminal recording of step 1: bin/setup.sh installs pyspark 4.1.4, pyiceberg 0.12.0 and duckdb 2.0.1](film/gifs/01-setup.gif)

### 2. Download the jars

```bash
bin/fetch_jars.sh
```

Six jars: the Iceberg Spark runtime, the Iceberg AWS bundle (the AWS SDK that Iceberg's `S3FileIO` uses to write to MinIO), and the Kafka connector with its three dependencies (`spark-token-provider-kafka`, `kafka-clients` and `commons-pool2`). Each is checked against its published SHA-1. `jars/` is replaced only when all six pass.

![Terminal recording of step 2: six jars downloaded, each with its SHA-1 and ok](film/gifs/02-jars.gif)

### 3. Make the orders and the expected gold table

```bash
.venv/bin/python bin/generate.py
```

1,248 Kafka messages for 1,200 orders over 7 days in December 2026: 61 are test orders and 48 are replays of an order sent earlier. `generate.py` also writes the expected gold table, which step 9 checks against.

![Terminal recording of step 3: generate.py prints messages=1248 orders=1200 replayed=48 test=61](film/gifs/03-data.gif)

### 4. Start Kafka, MinIO and the Iceberg REST catalog

```bash
bin/services.sh local up
```

It creates the MinIO bucket `warehouse`, where the Iceberg tables go. The first local start builds MinIO from source and resolves the Kafka and REST catalog jars, which takes a few minutes. `bin/services.sh compose up` starts the same services with Docker; if you use it, use `bin/services.sh compose down` in step 10.

![Terminal recording of step 4: MinIO, the bucket, Kafka and the REST catalog report ready](film/gifs/04-services.gif)

### 5. Send the orders to Kafka and create the namespace

```bash
.venv/bin/python bin/produce_orders.py
.venv/bin/python bin/create_namespace.py
```

The producer writes each line of `data/orders.jsonl` to the `orders` topic, keyed by order id. `create_namespace.py` creates the namespace `shop` through the REST catalog, because SDP on Spark 4.1.4 does not create the spec's `database` ([Workarounds](#workarounds-for-known-issues)).

![Terminal recording of step 5: 1248 messages produced to the orders topic, namespace shop created](film/gifs/05-orders.gif)

### 6. Bronze: a streaming table on the Kafka topic

Bronze reads the `orders` topic as a stream and keeps each message as it arrived. From [`transformations/bronze_orders.py`](transformations/bronze_orders.py):

```python
@dp.table
def bronze_orders() -> DataFrame:
    return (
        spark.readStream.format("kafka")
        .option("kafka.bootstrap.servers", KAFKA_BOOTSTRAP)
        .option("subscribe", "orders")
        .option("startingOffsets", "earliest")
        .load()
        .select(
            F.col("key").cast("string").alias("order_key"),
            F.col("value").cast("string").alias("payload"),
            F.col("offset").alias("kafka_offset"),
            F.col("timestamp").alias("ingested_at"),
        )
    )
```

`@dp.table` on a function that returns a streaming DataFrame defines a streaming table. Each run reads only the messages that are new since the last run. `startingOffsets` is `earliest`, so the first run reads the topic from its first message. Bronze keeps the raw payload with its Kafka offset and the producer's timestamp, so silver can be rebuilt without going back to Kafka. The function returns a DataFrame and never writes it: SDP writes the table.

![Terminal recording of step 6: the bronze_orders streaming table reads the orders topic](film/gifs/06-bronze.gif)

### 7. Silver and gold: SQL materialized views

Silver parses the JSON payload, drops test orders, and keeps one copy of each replayed order. From [`transformations/silver_orders.sql`](transformations/silver_orders.sql):

```sql
CREATE MATERIALIZED VIEW silver_orders AS
SELECT DISTINCT
       o.order_id,
       o.customer_id,
       o.amount,
       o.status,
       o.ordered_at
FROM (
  SELECT from_json(payload,
                   'order_id STRING, customer_id STRING, amount DECIMAL(10,2), status STRING, ordered_at TIMESTAMP') AS o
  FROM bronze_orders
)
WHERE o.status <> 'test';
```

Gold counts placed orders and sums their revenue per UTC day. From [`transformations/gold_daily_revenue.sql`](transformations/gold_daily_revenue.sql):

```sql
CREATE MATERIALIZED VIEW gold_daily_revenue AS
SELECT CAST(ordered_at AS DATE) AS day,
       COUNT(*)                 AS orders,
       SUM(amount)              AS revenue
FROM silver_orders
WHERE status = 'placed'
GROUP BY CAST(ordered_at AS DATE);
```

`FROM bronze_orders` and `FROM silver_orders` are the only links between the three files. SDP reads these references and runs bronze, then silver, then gold. A replayed message has the same payload as the first copy, so its parsed row is identical and `SELECT DISTINCT` keeps one. The grouped aggregation is in SQL, not in a Python function ([Workarounds](#workarounds-for-known-issues)).

![Terminal recording of step 7: silver_orders and gold_daily_revenue as CREATE MATERIALIZED VIEW statements](film/gifs/07-silvergold.gif)

### 8. Check the graph, then run the pipeline once

```bash
bin/run.sh
```

`spark-pipelines dry-run` checks the graph without reading or writing data. `spark-pipelines run` then runs the three flows in dependency order.

![Terminal recording of step 8: dry-run completes, then the three flows report COMPLETED](film/gifs/08-run.gif)

### 9. Read the tables back without Spark

```bash
.venv/bin/python bin/read_back.py
```

PyIceberg loads each table through the REST catalog and reads its data files from MinIO. DuckDB then queries the gold table. Every count and every day matches the Python recompute.

![Terminal recording of step 9: every table ok, DuckDB top days, read-back passed](film/gifs/09-readback.gif)

### 10. Stop the services

```bash
bin/services.sh local down
```

![Terminal recording of step 10: the services stop](film/gifs/10-down.gif)

If you used `bin/services.sh compose up` in step 4, run `bin/services.sh compose down` instead. It removes the containers and their volumes, with the Kafka topic and the tables. `bin/services.sh local down` waits until each service has exited. To run the steps again, delete `data/` only after the down command succeeds, then start from step 3.

## How the pipeline is built

| File | Dataset | What it does |
|---|---|---|
| [`transformations/bronze_orders.py`](transformations/bronze_orders.py) | `bronze_orders` | `@dp.table` streaming table over the `orders` Kafka topic: key, raw payload, offset, producer timestamp |
| [`transformations/silver_orders.sql`](transformations/silver_orders.sql) | `silver_orders` | `CREATE MATERIALIZED VIEW`: `from_json` with a fixed schema, `status <> 'test'`, `SELECT DISTINCT` |
| [`transformations/gold_daily_revenue.sql`](transformations/gold_daily_revenue.sql) | `gold_daily_revenue` | `CREATE MATERIALIZED VIEW ... GROUP BY` day over placed orders |
| [`spark-pipeline.template.yml`](spark-pipeline.template.yml) | | pipeline name, checkpoint storage, `catalog: lake`, `database: shop`, the `transformations/**` glob |
| [`bin/run.sh`](bin/run.sh) | | writes the Iceberg catalog settings to `data/conf/spark-defaults.conf`, then `spark-pipelines dry-run` and `spark-pipelines run` |

SDP infers the order from the table references: bronze first, then silver, then gold. No file calls `.write`, `saveAsTable` or `start()`.

The Iceberg catalog `lake` is Iceberg's `SparkCatalog` with `type=rest` and `io-impl=org.apache.iceberg.aws.s3.S3FileIO`, pointed at MinIO with path-style access. The S3 settings are in [`bin/env.sh`](bin/env.sh), which the shell scripts read; `bin/read_back.py` has the same credentials. The credentials (`demo-admin` / `demo-password`) are fixed and are the same ones `compose.yaml` gives MinIO and the REST catalog. The scripts ignore any AWS profile, keys or endpoint in your shell, so a shell set up for real AWS does not send those to MinIO. These credentials are for this local demo only. The pipeline's checkpoints (`storage`) stay on the local disk in `data/pipeline-storage`.

## Workarounds for known issues

The demo avoids each of these known issues. Each workaround has a comment in the file it affects.

| Issue | What the demo does |
|---|---|
| A rerun can lose a flow's dependency on its upstream table and refresh the two at the same time ([SPARK-62332](https://issues.apache.org/jira/browse/SPARK-62332), fixed for the upcoming Spark 4.4.0. Spark 4.4.0 is not released yet, so every released version has the bug, Spark 4.1.4 included. SPARK-60555 was closed as its duplicate.) | `bin/demo.sh` runs the pipeline once per clean environment. Don't rerun the pipeline on the same tables. To run the steps again, run the down command from step 10, delete `data/`, then start from step 3. |
| Static or core Spark settings in a pipeline's configuration fail every flow with `CANNOT_MODIFY_STATIC_CONFIG` (SPARK-61825) | The catalog, jars and SQL extensions are not in `spark-pipeline.yml`. `bin/run.sh` writes them to a generated `data/conf/spark-defaults.conf`. |
| On Spark 4.1.4, SDP does not create the spec's `database` in the catalog. The first run stops with `SCHEMA_NOT_FOUND` for `lake.shop` (recorded in [NOTES.md](NOTES.md)) | `bin/create_namespace.py` creates `shop` through the REST catalog, with PyIceberg, before the first run. |
| Schema merging rejects TINYINT and SMALLINT columns against a wider integer column (SPARK-62751) | Bronze writes only string, bigint and timestamp columns. It does not select Kafka's int columns (`partition`, `timestampType`), so the issue does not arise. |
| Grouped aggregations fail in Python pipeline functions (open P1) | Silver and gold are SQL. |
| A streaming table that reads a materialized view from the same pipeline duplicates rows on every run (SPARK-62025); streaming reads of Iceberg tables have open initial-load issues | The only streaming read is bronze from Kafka. Silver and gold are materialized views that read their input in batch. |
| In local mode, `spark-pipelines` starts its Spark Connect server in a second JVM that doesn't get `--jars` | The jars go in `spark-defaults.conf` (`spark.jars`), which every JVM reads. |

### If a step stops or warns

- **Step 3 says `data/` holds an earlier run.** Stop the services (step 10), delete `data/`, and run step 3 again.
- **Step 4 says a port is in use.** Another process, or services from an earlier `up`, holds the port that the message names. The demo uses 29392 and 29393 for Kafka, 9000 and 9001 for MinIO, and 8181 for the REST catalog. Stop what holds the port first. The first local start logs the MinIO build to `data/logs/minio-build.log`.
- **Step 5 prints two `WARN` lines.** The JVM reports `jdk.incubator.vector` and that no native Hadoop library loaded. Neither stops the producer.
- **Step 5 fails in the producer.** Spark's log is on stderr. `bin/demo.sh` saves it to `data/logs/produce.log` and prints its end. In local mode the services log to `data/logs/minio.log`, `kafka.log` and `rest.log`.

## 🚧 Compatibility

| Component | Version this demo runs | Notes |
|---|---|---|
| Apache Spark (`pyspark[pipelines]`) | 4.1.4 | The newest Spark that a released Iceberg Spark runtime supports |
| Apache Iceberg Spark runtime | `iceberg-spark-runtime-4.1_2.13:1.12.0` | Iceberg 1.12.0 publishes no runtime for Spark 4.2 or 4.3 |
| Iceberg AWS bundle | `iceberg-aws-bundle:1.12.0` | The AWS SDK for `S3FileIO` |
| Iceberg REST catalog | `apache/iceberg-rest-fixture:1.10.1` (Compose), or `RESTCatalogServer` from the 1.12.0 jars (local) | A test fixture with a SQLite backend, not a production catalog |
| MinIO | `chainguard/minio` pinned by digest (Compose), or MinIO's last source commit built with `go install` (local) | MinIO no longer publishes images or binaries, and its GitHub repository is archived. MinIO is the only store this demo runs. The S3 endpoint and credentials are in `bin/env.sh` for the shell scripts, in `bin/read_back.py`, and in `compose.yaml` for the Compose services. |
| Kafka broker | 4.0.0 | Spark's Kafka connector uses kafka-clients 3.9.1 on Spark 4.1.4 |
| PyIceberg | 0.12.0 | Reads the tables back without Spark |
| DuckDB | 2.0.1 | Queries the gold table from PyIceberg's scan |

**Spark 4.3.0 does not work yet.** Iceberg has not released a Spark 4.3 runtime, and the 1.12.0 runtime for Spark 4.1 fails on Spark 4.3.0 when the pipeline graph is created: `class org.apache.iceberg.spark.source.SparkView can not implement org.apache.spark.sql.connector.catalog.View, because it is not an interface`. [NOTES.md](NOTES.md) records that run. Once Iceberg releases a Spark 4.3 runtime, set `ICEBERG_SPARK_RUNTIME` in [`versions.env`](versions.env) and run with `SPARK_VERSION=4.3.0`.

## What this demo leaves to you

- **Incremental reruns:** a second `spark-pipelines run` would read only the new Kafka messages into bronze and refresh silver and gold. Because of SPARK-62332, this demo doesn't show it.
- **Change data capture:** Auto CDC (`dp.create_auto_cdc_flow`) applies inserts, updates and deletes. The API first appears in Spark 4.2.0, and the programming guide documents it from Spark 4.3.0. No released Iceberg runtime supports either version, so this demo can't use it on Iceberg yet.
- **A production catalog and storage:** the REST catalog here is Iceberg's test fixture, and the S3 credentials are fixed. Use a production REST catalog and your cloud's object storage with real credentials.
- **Data quality tests:** this demo checks its output with its own script. For declared tests on the same tables, dbt's testing is more complete than anything SDP has today.

## 🧪 Verification

[`.github/workflows/demo-24-kafka-to-iceberg-sdp.yml`](../../.github/workflows/demo-24-kafka-to-iceberg-sdp.yml) runs `bin/demo.sh` twice in a row for each way of starting the services, Compose and local, so four runs from a clean state. A run fails if `bin/read_back.py` finds any difference: a row count of any table, any row of the gold table, or the DuckDB total. It does not compare the bronze and silver rows one by one. [NOTES.md](NOTES.md) records the environment and the output of the runs.
