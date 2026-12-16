# Demo 24: ETL on Apache Iceberg with Apache Spark Declarative Pipelines, from Kafka to gold

Ingest order events from Kafka into a bronze Apache Iceberg table, clean them into silver, and build a gold revenue table, all as one Apache Spark Declarative Pipelines (SDP) project. The tables live in MinIO (S3-compatible storage) behind an Iceberg REST catalog, so engines other than Spark can read them. The demo proves that: PyIceberg and DuckDB read the tables back without Spark.

Every run checks itself. `bin/generate.py` makes 1,200 orders from a fixed seed, including 61 test orders and 48 messages that the producer sends twice, and computes the expected gold table in plain Python. After the pipeline runs, `bin/read_back.py` reads each Iceberg table from MinIO and fails unless every row count and every day of revenue match. Two clean runs in a row on Spark 4.1.4 and Iceberg 1.12.0 matched all 7 days ([NOTES.md](NOTES.md)).

```
Kafka topic "orders" ──stream──► bronze_orders        streaming table, Python: every message, raw
                                     │
                                     ▼
                                 silver_orders        materialized view, SQL: parsed, typed,
                                     │                no test orders, replays removed
                                     ▼
                                 gold_daily_revenue   materialized view, SQL: orders and revenue per day
                                     │
                 Iceberg REST catalog + MinIO  ──►  PyIceberg, DuckDB, Spark SQL, Trino, BI tools
```

## 🚀 Run it

You need Docker with Compose v2, Java 17 or 21, and [`uv`](https://docs.astral.sh/uv/). Run from this folder:

```bash
bin/setup.sh        # .venv with pyspark[pipelines]==4.1.4, pyiceberg 0.12.0 and duckdb 2.0.1
bin/fetch_jars.sh   # Iceberg runtime, Iceberg AWS bundle and Kafka connector jars into jars/, SHA-1 checked
bin/demo.sh         # data -> services -> orders into Kafka -> dry-run -> run -> read back
```

`bin/demo.sh` deletes `data/` and restarts the services first, so each run starts clean. A passing run ends like this:

```
Flow lake.shop.bronze_orders has COMPLETED.
Flow lake.shop.silver_orders has COMPLETED.
Flow lake.shop.gold_daily_revenue has COMPLETED.
Run is COMPLETED.
ok   bronze_orders       rows=1248 (expected 1248)
ok   silver_orders       rows=1139 (expected 1139)
ok   gold_daily_revenue  rows=7 (expected 7)
ok   gold_daily_revenue  all 7 days match the Python recompute
gold_daily_revenue is at s3://warehouse/shop/gold_daily_revenue
DuckDB, top days by revenue: 2026-12-02 158 orders 19976.79; 2026-12-07 158 orders 19803.84; 2026-12-05 146 orders 18849.25
ok   DuckDB total revenue 128032.72 (expected 128032.72)
read-back passed
```

Without Docker, `bin/demo.sh local` starts the same three services on the same ports (Kafka 29392, MinIO 9000, REST catalog 8181). It builds MinIO from source with `go install` (Go 1.24 or later), and runs released Kafka 4.0.0 and Iceberg 1.12.0 jars that Maven resolves (`lib/kafka/pom.xml`, `lib/rest/pom.xml`).

## Step by step

`bin/demo.sh local` runs these commands in this order, from this folder. Each GIF is that step from one recording, made from a fresh clone on a clean Linux machine with Spark 4.1.4 ([film/storyboard.md](film/storyboard.md)).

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

The Iceberg Spark runtime, the Iceberg AWS bundle (the AWS SDK that Iceberg's `S3FileIO` uses to write to MinIO) and the Kafka connector with its two dependencies, each checked against its published SHA-1.

![Terminal recording of step 2: six jars downloaded, each with its SHA-1 and ok](film/gifs/02-jars.gif)

### 3. Make the orders and the expected gold table

```bash
export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf
.venv/bin/python bin/generate.py
```

1,248 Kafka messages for 1,200 orders over 7 days in December 2026: 61 are test orders and 48 are replays of an order sent earlier.

![Terminal recording of step 3: generate.py prints messages=1248 orders=1200 replayed=48 test=61](film/gifs/03-data.gif)

### 4. Start Kafka, MinIO and the Iceberg REST catalog

```bash
bin/services.sh local up
```

`bin/services.sh compose up` starts the same services with Docker. The first local start builds MinIO from source (its build log goes to `data/logs/minio-build.log`) and resolves the Kafka and REST catalog jars, which takes a few minutes. It creates the MinIO bucket `warehouse`, where the Iceberg tables go.

![Terminal recording of step 4: MinIO, the bucket, Kafka and the REST catalog report ready](film/gifs/04-services.gif)

### 5. Send the orders to Kafka and create the namespace

```bash
.venv/bin/python bin/produce_orders.py 2>/dev/null
.venv/bin/python bin/create_namespace.py
```

`2>/dev/null` hides Spark's startup log.

![Terminal recording of step 5: 1248 messages produced to the orders topic, namespace shop created](film/gifs/05-orders.gif)

### 6. Bronze: a streaming table on the Kafka topic

```bash
sed -n '/^@dp.table/,$p' transformations/bronze_orders.py
```

`@dp.table` defines a streaming table. Bronze keeps the raw payload with its Kafka offset and arrival time, so silver can be rebuilt without going back to Kafka.

![Terminal recording of step 6: the bronze_orders streaming table reads the orders topic](film/gifs/06-bronze.gif)

### 7. Silver and gold: SQL materialized views

```bash
grep -hv '^--' transformations/silver_orders.sql transformations/gold_daily_revenue.sql
```

Silver parses the JSON with a fixed schema, drops test orders, and keeps one copy of each replayed order with `SELECT DISTINCT`. Gold counts placed orders and sums their revenue per UTC day.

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

To run the steps again, run `bin/services.sh local down`, delete `data/`, and start from step 3. Rerunning the pipeline on the same tables is not safe until SPARK-60555 ships (see below).

## How the pipeline is built

| File | Dataset | What it does |
|---|---|---|
| [`transformations/bronze_orders.py`](transformations/bronze_orders.py) | `bronze_orders` | `@dp.table` streaming table over the `orders` Kafka topic: key, raw payload, offset, arrival time |
| [`transformations/silver_orders.sql`](transformations/silver_orders.sql) | `silver_orders` | `CREATE MATERIALIZED VIEW`: `from_json` with a fixed schema, `status <> 'test'`, `SELECT DISTINCT` |
| [`transformations/gold_daily_revenue.sql`](transformations/gold_daily_revenue.sql) | `gold_daily_revenue` | `CREATE MATERIALIZED VIEW ... GROUP BY` day over placed orders |
| [`spark-pipeline.template.yml`](spark-pipeline.template.yml) | | pipeline name, checkpoint storage, `catalog: lake`, `database: shop`, the `transformations/**` glob |
| [`bin/run.sh`](bin/run.sh) | | writes the Iceberg catalog settings to `data/conf/spark-defaults.conf`, then `spark-pipelines dry-run` and `spark-pipelines run` |

SDP infers the order from the table references: bronze first, then silver, then gold. No file calls `.write`, `saveAsTable` or `start()`.

The Iceberg catalog `lake` is Iceberg's `SparkCatalog` with `type=rest` and `io-impl=org.apache.iceberg.aws.s3.S3FileIO`, pointed at MinIO with path-style access. The S3 credentials come from the `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` environment variables. The defaults (`demo-admin` / `demo-password`) are for this local demo only. The pipeline's checkpoints (`storage`) stay on the local disk in `data/pipeline-storage`.

## Workarounds for known issues

The demo avoids each of these open issues. Each workaround is labeled at the line it affects.

| Issue | What the demo does |
|---|---|
| A rerun can refresh tables in the wrong order (SPARK-60555, fix targeted for Spark 4.4.0) | `bin/demo.sh` runs the pipeline once per clean environment. The demo has no "run it again" step. |
| Static settings in the pipeline spec can fail to apply at startup (SPARK-61825) | The catalog, jars and SQL extensions are not in `spark-pipeline.yml`. `bin/run.sh` writes them to a generated `data/conf/spark-defaults.conf`. |
| A first run can fail when the catalog has no current namespace (SPARK-62202) | `bin/create_namespace.py` creates `shop` through the REST catalog before the first run. |
| A narrow integer column can be rejected by a wider Iceberg type on a later run (SPARK-62751) | Bronze casts every Kafka column explicitly (`offset` to `bigint`). |
| Grouped aggregations fail in Python pipeline functions (open P1) | Silver and gold are SQL. |
| A streaming read of a fully refreshed materialized view replays rows (SPARK-62025); streaming reads of Iceberg tables have open initial-load issues | The only streaming read is bronze from Kafka. Silver and gold are materialized views that read their input in batch. |
| In local mode, `spark-pipelines` starts its Spark Connect server in a second JVM that doesn't get `--jars` | The jars go in `spark-defaults.conf` (`spark.jars`), which every JVM reads. |

## 🚧 Compatibility

| Component | Version this demo runs | Notes |
|---|---|---|
| Apache Spark (`pyspark[pipelines]`) | 4.1.4 | The newest Spark that a released Iceberg Spark runtime supports |
| Apache Iceberg Spark runtime | `iceberg-spark-runtime-4.1_2.13:1.12.0` | Iceberg 1.12.0 publishes no runtime for Spark 4.2 or 4.3 |
| Iceberg AWS bundle | `iceberg-aws-bundle:1.12.0` | The AWS SDK for `S3FileIO` |
| Iceberg REST catalog | `apache/iceberg-rest-fixture:1.10.1` (Compose), or `RESTCatalogServer` from the 1.12.0 jars (local) | A test fixture with a SQLite backend, not a production catalog |
| MinIO | `chainguard/minio` pinned by digest (Compose), or MinIO's last source commit built with `go install` (local) | MinIO no longer publishes images or binaries, and its GitHub repository is archived. Any S3-compatible store works: change the endpoint in `bin/run.sh`, `bin/read_back.py` and the catalog settings. |
| Kafka broker | 4.0.0 | Spark's Kafka connector uses kafka-clients 3.9.1 on Spark 4.1.4 |
| PyIceberg | 0.12.0 | Reads the tables back without Spark |
| DuckDB | 2.0.1 | Queries the gold table from PyIceberg's scan |

**Spark 4.3.0 does not work yet.** The Iceberg 1.12.0 runtime for Spark 4.1 fails on Spark 4.3.0 with `IncompatibleClassChangeError` on the first catalog call, and Iceberg has not released a Spark 4.3 runtime ([demo 23's NOTES](../23_app_analytics_sdp/NOTES.md) records the error). Once it does, set `ICEBERG_SPARK_RUNTIME` in [`versions.env`](versions.env) and run with `SPARK_VERSION=4.3.0`.

## What this demo leaves to you

- **Incremental reruns:** a second `spark-pipelines run` would read only the new Kafka messages into bronze and refresh silver and gold. Because of SPARK-60555, this demo doesn't show it.
- **Change data capture:** Auto CDC (`dp.create_auto_cdc_flow`) applies inserts, updates and deletes, and needs Spark 4.3 or later, so it can't run on Iceberg until a Spark 4.3 runtime exists.
- **A production catalog and storage:** the REST catalog here is Iceberg's test fixture, and the S3 credentials are fixed. Use a production REST catalog and your cloud's object storage with real credentials.
- **Data quality tests:** this demo checks its output with its own script. For declared tests on the same tables, dbt's testing is more complete than anything SDP has today.

## 🧪 Verification

[`.github/workflows/demo-24-kafka-to-iceberg-sdp.yml`](../../.github/workflows/demo-24-kafka-to-iceberg-sdp.yml) runs `bin/demo.sh` twice from a clean state, once with Compose and once with local services, and fails if `bin/read_back.py` finds any difference. [NOTES.md](NOTES.md) records the environment and the output of the runs.
