# 21: Spark on one machine, before and after Project Feather

The same local work, measured unchanged on every Spark line from 3.5 to 4.3 and on a master build:
a fresh process's first query, small queries over a 1,000-row file, a test suite of tiny DataFrames,
pandas in and out, Spark Connect cold start, the Arrow cache and local repartition.

Verified on PySpark 3.5.10, 4.0.5, 4.1.4, 4.2.1 and 4.3.0 (Java 17 and 21) and master `8c456f4`
(Java 21). Results and the machine they came from: [NOTES.md](NOTES.md).

## Quick start

```bash
# one venv per version, e.g. with uv
uv venv envs/spark-4.3.0 --python 3.11
uv pip install --python envs/spark-4.3.0/bin/python pyspark==4.3.0 pandas pyarrow grpcio grpcio-status googleapis-common-protos zstandard

ENVS=$PWD/envs ./run.sh 4.3.0 17 tour.py plan        # a small query's plan, single-task off then on
ENVS=$PWD/envs ./run.sh 4.3.0 17 tour.py suite       # a tiny test suite, list vs pandas fixtures
ENVS=$PWD/envs ./ladder.sh                           # every measurement on every build (about 25 min)
python3 summarize.py                                 # results/summary.json and the tables
```

`run.sh <build> <java> <script>` picks the version's venv (or `MASTER=<spark home>` for a source
build) and the JDK.

## Spark set up for local work (4.3)

```python
# SPARK_LOCAL_CONNECT_REUSE=1 in the environment: the first run starts a local Connect server,
# every later process reconnects (stop it with: python -m pyspark.sql.connect.local_server --stop)
spark = (SparkSession.builder.remote("local[*]")
         .config("spark.sql.optimizer.singleTaskExecution.enabled", "true")
         .config("spark.sql.shuffle.partitions", "16")      # your core count
         .getOrCreate())
```

## Files

```
common.py          session, the five small queries, the 1,000-row file, result records
cold.py            a fresh process: session start and first query
warm.py            small queries, rebuilt every run, single-task off and on
suite.py           200 tiny DataFrames from a list or from pandas
pandas_io.py       createDataFrame(pdf) then toPandas()
connect_cold.py    a fresh Connect client against a running server
reuse_cold.py      a fresh process with SPARK_LOCAL_CONNECT_REUSE=1 (SPARK-57787)
cache.py           Arrow-native cache vs the default serializer
pipelined.py       local repartition (SPARK-57399, master, internal)
ladder.sh, profile.sh, connect_rest.sh, reuse.sh   the runs behind NOTES.md
tour.py            the guided, filmable version
hello.py           one question from a new process over Spark Connect (the reuse example)
examples/          the post's worked examples: explain_plan.py, test_orders.py (pytest), pandas_round_trip.py
anim/              the post's animations (HyperFrames sources; renders are ignored)
```
