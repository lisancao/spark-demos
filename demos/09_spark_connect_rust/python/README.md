# The PySpark side: Classic vs Connect, the wire, and the handoff

The Rust program one level up takes a query through Spark, Rust, DuckDB and Polars. These five PySpark
scripts are the companion pieces the long-form video ("Spark results into DuckDB and Polars over Spark
Connect") shows on screen before it gets to Rust: where the driver lives, when a wrong name fails, how
results come back as Arrow batches, and the three-line handoff to DuckDB and Polars. Each script prints
`PASS` or `FAIL`, and `./verify.sh` fails if any check fails.

| Script | Shows |
|---|---|
| `01_classic_driver.py` | Classic PySpark: Python starts the JVM and reaches into it over Py4J (`spark._jvm`); the JVM is a child of the Python process |
| `02_connect_session.py` | Spark Connect: `.remote(...)` instead of `.master(...)`; the session is `pyspark.sql.connect.session.SparkSession` and no JVM runs in your process |
| `03_first_action_errors.py` | A wrong column name passes `select()` and fails at the first request for the schema, because the server resolves names |
| `04_arrow_batches.py` | 1.7M rows in 8 partitions come back as 176 Arrow batches (8 x 22, at most 10,000 rows each, never across partitions) |
| `05_handoff.py` | `toArrow()` once; DuckDB queries the table by its variable name and Polars builds a DataFrame from the same Arrow, and both agree with Spark |

## Run it

```sh
python -m venv .venv && . .venv/bin/activate && pip install -r requirements.txt
docker compose -f ../compose.yaml up -d --wait        # a Spark Connect server on sc://localhost:15002
./verify.sh                                           # SPARK_REMOTE=sc://host:port to use another server
```

`01_classic_driver.py` runs Classic PySpark in its own process (it needs Java 17+), so it ignores
`SPARK_REMOTE`. The compose server is Spark 4.2.0; the outputs below are from Spark 4.3.0.

## Output (Spark 4.3.0, PySpark 4.3.0, DuckDB 2.0.1, Polars 2.2.0, Java 21, 2026-12-18)

```text
== 01_classic_driver.py
java.version: 21.0.13.1
PASS  the JVM is a child of this Python process
== 02_connect_session.py
child processes: none
PASS  no Java child process
== 03_first_action_errors.py
select returned: DataFrame
df.columns raised: [UNRESOLVED_COLUMN.WITH_SUGGESTION] A column, variable, or function parameter with name `idd` cannot be resolved. Did you mean one of the following? [`id`].
PASS  the error comes from the server, at the first request for the schema
== 04_arrow_batches.py
batches: 176
largest batch: 10000
maxRecordsPerBatch: 10000
PASS  8 partitions x 22 = 176
== 05_handoff.py
duckdb: [(0, 41500332.0), (1, 41583666.0), (2, 41667000.0)]
polars: [(0, 41500332.0), (1, 41583666.0), (2, 41667000.0)]
PASS  DuckDB and Polars agree with Spark
```
