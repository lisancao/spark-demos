# Metric views from Rust and Swift, sliced in Polars and DuckDB

Demo 01 defines a [metric view](../01_metrics_views) (Spark 4.2, SPARK-54119) in YAML and queries it
with `MEASURE()` from Python, JDBC and an agent. Demo 09 pulls Spark results into
[DuckDB and Polars from Rust](../09_spark_connect_rust). This demo puts the two together: one Rust
program registers demo 01's `delivery_metrics` view in Spark's catalog, asks for its measures over
Spark Connect, and slices the Arrow results in Polars and DuckDB. A second executable uses Apache's
Swift Connect client to query the same catalog object and asserts the same monthly values. The demo
also checks what DuckDB and Polars can see of a catalog on their own, without Spark.

The program, in order:

1. **Register the definition.** `metrics/delivery_metrics.yaml` becomes `default.delivery_metrics`
   in a Hive metastore (`CREATE VIEW ... WITH METRICS LANGUAGE YAML`).
2. **`MEASURE()` into Polars.** The month and the by-region measures come back as Arrow IPC
   (`to_arrow()`) and are read with Polars' `IpcReader`.
3. **One grain, sliced and rolled up in Polars.** The region x day grain (150 rows) is sliced
   locally (metro's worst days) and then rolled up: the additive measures add up to Spark's
   numbers, the ratio rebuilt from its parts matches, and the mean of the rates and the sum of the
   distinct counts don't (printed as `DIFFERS`, on purpose).
4. **The raw-rows alternative.** The 79,000 session rows come to the client and Polars reimplements
   the measures; the numbers match, with the formula written a second time.
5. **DuckDB joins Spark's measures** to a promo-spend table that exists only in the client.
6. **Catalogs without Spark.** DuckDB's `iceberg` and `uc_catalog` extensions load from duckdb-rs,
   and with `UC_URL` set, DuckDB attaches a Unity Catalog OSS server and polars-io's Unity Catalog
   client lists its tables. Neither sees the metric view, which lives in Spark's catalog.
7. **The same view from Swift.** Apache's Swift Connect client sends the same `MEASURE()` query and
   asserts the month is 79,000 sessions, 7,295 conversions, a 0.09234177215189873 conversion rate
   and 9,994 active users.

Every cross-check prints `PASS` or `FAIL`; `./verify.sh` fails on any `FAIL`. `NOTES.md` has the
numbers from the verified runs.

## What you need

| Requirement | Why |
|---|---|
| Rust 1.98 | polars 0.55 needs it; `rust-toolchain.toml` pins it |
| `protoc` | the Spark Connect client compiles its `.proto` files at build time (29.3 was used) |
| C++ toolchain and CMake | DuckDB builds from source (`bundled`) |
| Docker | the Spark 4.2.0 Connect server in `compose.yaml` |
| uv | generating the dataset (numpy, pyarrow) |
| optional: a Unity Catalog OSS server | section 6's catalog checks (`UC_URL=http://host:port`) |

## Run it

```sh
uv run --no-project --with numpy --with pyarrow python tools/generate_data.py   # data/, same rows as demo 01
docker compose up -d --wait            # Spark 4.2.0 Connect server on sc://localhost:15017
./verify.sh                            # or: UC_URL=http://localhost:8080 ./verify.sh
./verify-swift.sh                      # Apache Swift client, same registered metric view
docker compose down -v
```

`CONNECT_PORT` and `UI_PORT` change the published ports. The server is the official image with
nothing added; the metric view lives in an embedded Derby metastore on a named volume, so it
survives a restart (`down -v` removes it).

## Things that bit

- **polars 0.55.2 with `ipc` needs `parquet` too.** Without it `polars-stream` fails to compile
  (`cannot find parquet in io_sources`).
- **`DESCRIBE TABLE EXTENDED` can't be a subquery** (`PARSE_SYNTAX_ERROR`), so the program collects
  it and filters the rows in Rust.
- **polars-io's Unity Catalog client is behind its `catalog` feature**, which the `polars` crate
  doesn't re-export; depend on `polars-io` directly. It's an async REST client (catalogs, schemas,
  table info, credentials), so it needs a tokio runtime.
- **DuckDB's `uc_catalog` extension loads under the name `unity_catalog`** and resolves a table
  through the catalog's REST API, then reads its Delta files itself, so the storage location has
  to be readable from the client (a `file://` path inside the catalog server's container isn't).

## Versions this was verified with

| Component | Version |
|---|---|
| Spark Connect server | 4.2.0 (`apache/spark:4.2.0-scala2.13-java21-python3-ubuntu`) |
| `apache-spark-connect` (Rust client) | 4.2.0 |
| `arrow` (arrow-rs) | 60 |
| `duckdb` (duckdb-rs) | 1.20000.1, DuckDB v2.0.0 (`bundled`, `vtab-arrow`) |
| `polars`, `polars-io` | 0.55.2 (`polars-io` with `catalog`) |
| Unity Catalog OSS (section 6) | 0.4.1 |
| Rust | 1.98.1 |
| Apache Spark Connect for Swift | revision `8f50143` (2026-11-09) |
| Swift | 6.4.3 (`swift:6.4`) |
