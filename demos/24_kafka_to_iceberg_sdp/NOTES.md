# Results

## Environment

Run on 2026-12-17 on a clean Linux x86_64 worker, from a fresh clone of commit `6908bd1`: `bin/demo.sh local` twice, then `bin/demo.sh compose` twice with dummy AWS settings in the shell (see below). The first round, on 2026-12-16 from `e43c02c`, printed the same lines.

- Apache Spark 4.1.4 (`pyspark[pipelines]==4.1.4`), OpenJDK 21.0.13, Python 3.12.3, uv 0.13.5, Maven 3.8.7, Go 1.27.5
- `iceberg-spark-runtime-4.1_2.13-1.12.0.jar`, `iceberg-aws-bundle-1.12.0.jar`, `spark-sql-kafka-0-10_2.13-4.1.4.jar`, `spark-token-provider-kafka-0-10_2.13-4.1.4.jar`, `kafka-clients-3.9.1.jar`, `commons-pool2-2.12.1.jar`, each checked against its published SHA-1
- Kafka broker 4.0.0 (`kafka_2.13-4.0.0.jar`); Iceberg REST catalog `org.apache.iceberg.rest.RESTCatalogServer` from `iceberg-open-api-1.12.0-test-fixtures.jar` with a SQLite backend and `S3FileIO`; MinIO built with Go 1.27.5 from `github.com/minio/minio@v0.0.0-20260212201848-7aac2a2c5b7c`
- PyIceberg 0.12.0, pyarrow 26.0.1, DuckDB 2.0.1

The Compose path (`bin/demo.sh compose`, with `chainguard/minio` and `apache/iceberg-rest-fixture:1.10.1`) also runs in CI ([workflow](../../.github/workflows/demo-24-kafka-to-iceberg-sdp.yml)). On the worker another process holds port 15002, and it was stopped for the runs (see "Found while building this").

## Four clean runs, Spark 4.1.4

Evidence record: the full output of the first `bin/demo.sh local` in a fresh clone, uncut. The other three runs printed the same lines, with two differences.

The `building MinIO from source` line shows only when `lib/minio/bin/` has no MinIO server. Thus the second local run does not print it. The Compose runs do not print it or `Kafka ready`. Compose gets MinIO from an image and waits for the Kafka health check itself:

```
messages=1248 orders=1200 replayed=48 test=61 silver_rows=1139 gold_days=7
building MinIO from source (first start only; log in data/logs/minio-build.log)
MinIO ready
bucket warehouse ready
Kafka ready
REST catalog ready
{"produced": 1248, "topic": "orders"}
namespaces: [('shop',)]
== spark-pipelines dry-run
Run is COMPLETED.
== spark-pipelines run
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

Of the 1,248 messages, 48 are replays of an earlier order and 61 carry test orders, so silver keeps 1,139 orders. Gold counts the 1,012 placed orders (silver without the cancelled ones) across 7 days.

## Checks on 2026-12-17 (commit `c426033`)

Run on a clean Linux x86_64 worker (OpenJDK 21.0.13, Maven 3.8.7, Go 1.27.5, uv 0.13.5), each from a fresh clone.

- **No namespace step.** With `bin/create_namespace.py` left out, `bin/run.sh` stops at the dry-run while it creates the dataflow graph. SDP on Spark 4.1.4 does not create the spec's `database: shop` (error under "Found while building this").
- **Spark 4.3.0.** `SPARK_VERSION=4.3.0 bin/setup.sh`, `bin/fetch_jars.sh` (the Iceberg 1.12.0 runtime for Spark 4.1, with `spark-sql-kafka-0-10_2.13-4.3.0`, `kafka-clients-3.9.2` and `commons-pool2-2.13.1`), then `bin/demo.sh local`. The dry-run fails when it creates the dataflow graph (error under "Found while building this").
- **AWS settings in the caller's shell.** `bin/demo.sh local` (on `c426033`) and `bin/demo.sh compose` (twice on `6908bd1`) with `AWS_PROFILE`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN`, `AWS_ENDPOINT_URL` and `AWS_REGION` set to dummy values passed: `bin/env.sh` replaces them with the demo's MinIO settings.
- **Interrupted jar download.** `bin/fetch_jars.sh` stopped after two jars left the old `jars/` in place and no staging folder. With no `jars/` before it, an interrupted download left no `jars/`, and `bin/demo.sh` stopped with `no complete jars/: run bin/fetch_jars.sh first`.
- **`bin/services.sh local down` twice.** The first prints `rest stopped`, `kafka stopped`, `minio stopped` after each process has exited; the second does nothing and exits 0.

## Film

`film/kafka_to_iceberg.tape` was recorded on 2026-12-18 from a fresh clone of commit `bed5cdf`, on a clean Linux x86_64 machine, with VHS 0.10.0 in the chapter format (1280x720, JetBrains Mono 20). It types the README's commands: the `export` line before step 1, and step 5 without a redirect, so the producer's two JVM `WARN` lines show. The uv, Go and Maven caches were empty, so step 1 built the venv, step 2 downloaded the jars, and step 4 built MinIO and resolved the Kafka and REST catalog classpaths. Each step is its own clip; the services and `data/` carry over from one step to the next. Package downloads on that machine went through internal mirrors of PyPI, Maven Central and the Go module proxy, set off camera.

| step | starts at | seconds |
|---|---|---|
| 1 setup | 0.0 | 30.5 |
| 2 jars | 30.5 | 16.0 |
| 3 data | 46.5 | 8.9 |
| 4 services | 55.4 | 132.2 |
| 5 orders | 187.6 | 17.4 |
| 6 bronze | 205.0 | 12.0 |
| 7 silver and gold | 217.0 | 15.0 |
| 8 run | 232.1 | 34.6 |
| 9 read back | 266.7 | 12.2 |
| 10 down | 278.9 | 5.8 |

The full cut is 284.8 s. Step 4 is long because it builds MinIO from source.

The GIFs in `film/gifs/` (960 px, 12 fps) are cut from those clips. The MP4s, the full cut and its cue sheet are kept outside git (`*.mp4` is ignored).

## Checks on 2026-12-17, round 3 (d762d00)

Arclet t018-r3, fresh clones of d762d00, dependencies only from the internal proxies.

- `bin/demo.sh local` twice and `bin/demo.sh compose` twice (with dummy `AWS_*` values in the shell): identical result lines (bronze 1248, silver 1139, gold 7 days, DuckDB 128032.72, `read-back passed`), and no containers or service processes left.
- Step 3 on the `data/` that `bin/demo.sh` leaves: `generate.py` stops with "data/ holds an earlier run". Before this check was added, steps 3 to 10 on that `data/` gave bronze 0 rows: the old streaming checkpoint had already read offsets 0 to 1247.
- Steps 3 to 10 with `bin/services.sh compose up` and `compose down`, twice: bronze 1248 and `read-back passed` each time, no containers left.
- `local up`, then `bin/demo.sh`: the local services are stopped first, and the run passes. `compose up`, then `bin/demo.sh local`: the containers are stopped first, and bronze is 1248, not 2496.
- A second `local up` stops with `port 29392 is in use`, and `local down` still stops all three services.
- Re-filmed from a fresh clone of d762d00 with empty caches: VHS 0.10.0, chapter 1280x720, 270.5 s, 10 steps.

## Found while building this

- **No namespace step.** The dry-run stops with ``AnalysisException: [SCHEMA_NOT_FOUND] The schema `lake`.`shop` cannot be found.`` The REST catalog log has `NoSuchNamespaceException: Namespace does not exist: shop`.
- **Spark 4.3.0.** The dry-run stops with `class org.apache.iceberg.spark.source.SparkView can not implement org.apache.spark.sql.connector.catalog.View, because it is not an interface`.
- **MinIO's distribution has ended.** `minio/minio` is gone from Docker Hub, `quay.io/minio/minio` needs a login, and the GitHub repository is archived (checked 2026-12-16). Compose uses Chainguard's `chainguard/minio` image, pinned by digest. The no-Docker path builds MinIO's last commit from source with `go install`.
- **`silver` is a materialized view, not a streaming table.** A streaming read of an Iceberg table has open initial-load issues, and streaming from a materialized view replays rows (SPARK-62025). The only stream in the demo is bronze from Kafka.
- **Port 15002.** The local Spark Connect client always connects to `sc://localhost:15002`. If another process holds that port, `spark-pipelines` fails with `Failed to bind to address 0.0.0.0/0.0.0.0:15002`. The 2026-12-16 runs used `unshare -n -m` with `lo` up. The later runs and every film stopped the process that held the port.
- **DuckDB 2.0** removed `fetchone()` from relations; `bin/read_back.py` uses `fetchall()`.
- **Maven Central rate limits.** GitHub's shared runners got HTTP 429 from Maven Central for the jar downloads, so `bin/fetch_jars.sh` retries with backoff.
