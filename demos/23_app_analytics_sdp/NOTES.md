# Results

## Environment

Run on 2026-12-16 on a Linux x86_64 dev box (kernel 7.0.0), with `bin/demo.sh local`:

- Apache Spark 4.1.4 (`pyspark[pipelines]==4.1.4`), OpenJDK 21.0.13, Python 3.12.3, uv 0.13.5
- `iceberg-spark-runtime-4.1_2.13-1.12.0.jar`, `spark-sql-kafka-0-10_2.13-4.1.4.jar`, `kafka-clients-3.9.1.jar`, `postgresql-42.7.15.jar`, each checked against its published SHA-1
- PostgreSQL 16.16 (Ubuntu package), Kafka broker 4.0.0 (`kafka_2.13-4.0.0.jar`), Iceberg REST catalog `org.apache.iceberg.rest.RESTCatalogServer` from `iceberg-open-api-1.12.0-test-fixtures.jar` with a SQLite backend
- PyIceberg 0.12.0, pyarrow 26.0.1

The Compose path (`bin/demo.sh compose`) runs in CI, not on this machine. On this machine another process holds port 15002, so the runs used a private network namespace (see the port 15002 item under "Found while building this").

## Two clean runs, Spark 4.1.4

Both runs, from the committed code with the default `versions.env`, printed the same lines:

```
accounts=24 subscriptions=34 events=2081 dau_rows=164 revenue_rows=15
Postgres ready
Kafka ready
REST catalog ready
{"produced": 2081, "topic": "app_events"}
namespaces: [('app',)]
== spark-pipelines dry-run
Run is COMPLETED.
== spark-pipelines run
Flow lake.app.bronze_accounts has COMPLETED.
Flow lake.app.bronze_subscriptions has COMPLETED.
Flow lake.app.bronze_events has COMPLETED.
Flow lake.app.revenue_by_account has COMPLETED.
Flow lake.app.daily_active_users has COMPLETED.
Run is COMPLETED.
ok   bronze_accounts        rows=24 (expected 24)
ok   bronze_subscriptions   rows=34 (expected 34)
ok   bronze_events          rows=2081 (expected 2081)
ok   daily_active_users     rows=164 (expected 164)
ok   daily_active_users     all 164 rows match the Python recompute
ok   revenue_by_account     rows=15 (expected 15)
ok   revenue_by_account     all 15 rows match the Python recompute
top MRR: Account 04 (business) 249.49; Account 15 (business) 224.00; Account 16 (business) 224.00
total MRR: 2038.93
read-back passed
```

Of the 24 accounts, 15 have at least one active subscription. Free accounts and accounts whose subscriptions are all cancelled have no `revenue_by_account` row.

## Spark 4.3.0 with the Iceberg 1.12.0 runtime

The same steps with `SPARK_VERSION=4.3.0` and `iceberg-spark-runtime-4.1_2.13-1.12.0.jar` stop at `spark-pipelines dry-run`, on the first call to the `lake` catalog:

```
pyspark.errors.exceptions.connect.SparkConnectGrpcException: <_MultiThreadedRendezvous of RPC that terminated with:
	status = StatusCode.UNKNOWN
	details = "class org.apache.iceberg.spark.source.SparkView can not implement org.apache.spark.sql.connector.catalog.View, because it is not an interface (org.apache.spark.sql.connector.catalog.View is in unnamed module of loader 'app')"
```

A classic (non-Connect) Spark 4.3.0 session gives the same `IncompatibleClassChangeError` when it loads `org.apache.iceberg.spark.SparkCatalog`. `IcebergSparkSessionExtensions` itself loads. Iceberg 1.12.0 publishes Spark runtimes up to 4.1; its source tree has `spark/v3.5`, `v4.0`, `v4.1` and `v4.2`, and no `v4.3`.

## Found while building this

- In local mode, `spark-pipelines` starts its Spark Connect server in a second JVM. Jars passed as `--jars` or `--driver-class-path` don't reach it: the Iceberg extensions and catalog are then "not found" (`ClassNotFoundException`, `Cannot find catalog plugin class`) on both 4.1.4 and 4.3.0. `--conf` values do reach it. Jars listed as `spark.jars` in `SPARK_CONF_DIR/spark-defaults.conf` work.
- With the Postgres driver on `spark.jars`, the JDBC read fails with `java.sql.SQLException: No suitable driver` until the reader sets `.option("driver", "org.postgresql.Driver")`.
- The local Spark Connect client always connects to `sc://localhost` on port 15002. If another process holds 15002, `spark-pipelines` fails with `Failed to bind to address 0.0.0.0/0.0.0.0:15002`, and moving the server with `spark.connect.grpc.binding.port` doesn't move the client.
- The JDBC sources are read during `dry-run`, so dry-run needs the database to be up.

## Film

`film/app_analytics.tape` was recorded on 2026-12-16 from a fresh clone of commit `4534aaf`, on a clean Linux x86_64 machine, with VHS 0.10.0 in the chapter format (1280x720, JetBrains Mono 20). The machine had Java 21, uv, Maven, ttyd and the Ubuntu PostgreSQL 16 package, and nothing else prepared: step 1 built the venv, step 2 downloaded the jars, and step 4 resolved the Kafka and REST catalog classpaths. Each step is its own clip; the services and `data/` carry over from one step to the next.

| step | starts at | seconds |
|---|---|---|
| 1 setup | 0.0 | 25.8 |
| 2 jars | 25.8 | 12.2 |
| 3 data | 37.9 | 10.0 |
| 4 services | 47.9 | 83.2 |
| 5 events | 131.1 | 17.5 |
| 6 code | 148.6 | 11.8 |
| 7 run | 160.3 | 31.5 |
| 8 read back | 191.8 | 11.9 |
| 9 down | 203.7 | 3.0 |

The GIFs in `film/gifs/` (960 px, 12 fps) are cut from those clips. The MP4s, the full 206.6 s cut and its cue sheet are kept outside git (`*.mp4` is ignored).
