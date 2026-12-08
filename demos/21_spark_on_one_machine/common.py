"""Shared pieces: the session, the small queries, and the version facts each script records.

Every script runs unchanged on Spark 3.5 through master. Feather settings are only applied
on builds that have them (4.3 and later), so a 3.5 run is a true "before".
"""
import json, os, platform, statistics as st, subprocess, sys, time
from pyspark.sql import SparkSession, functions as F, Window
import pyspark

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "data")
SMALL = os.path.join(DATA, "orders_1k.parquet")
FEATHER = "spark.sql.optimizer.singleTaskExecution.enabled"
LOCAL_PROFILE_CONF = {
    FEATHER: "true",
    "spark.sql.shuffle.partitions": str(os.cpu_count()),
    "spark.sql.codegen.cache.maxEntries": "1000",   # internal, static; +20% on PDS-H in demo 19
}


def version():
    return pyspark.__version__


def major_minor():
    v = version().split(".")
    return int(v[0]), int(v[1])


def has_feather():
    return major_minor() >= (4, 3)


def java():
    out = subprocess.run(["java", "-version"], capture_output=True, text=True).stderr
    return out.splitlines()[0].split('"')[1]


def session(conf=None):
    b = SparkSession.builder.master("local[*]").config("spark.ui.enabled", "false")
    conf = dict(conf or {})
    if os.environ.get("LOCAL_PROFILE") == "1":
        # Spark set up for one machine: every switch here exists in 4.3 and master.
        conf = {**LOCAL_PROFILE_CONF, **conf}
    for k, v in conf.items():
        b = b.config(k, v)
    return b.getOrCreate()


def facts(spark, **extra):
    return {"spark": version(), "java": java(), "python": platform.python_version(),
            "local_profile": os.environ.get("LOCAL_PROFILE") == "1", **extra}


def make_small(spark=None):
    """Write the 1,000-row file with pyarrow, not Spark, so no Spark job warms the JVM
    before the query being timed. Same file on every version."""
    if os.path.exists(SMALL):
        return
    import numpy as np, pyarrow as pa, pyarrow.parquet as pq
    i = np.arange(1000, dtype="int64")
    amount = np.round(np.random.default_rng(7).random(1000) * 60 + 5, 2)
    os.makedirs(SMALL, exist_ok=True)
    pq.write_table(pa.table({"order_id": i, "store": i % 8, "item": i % 25, "amount": amount}),
                   os.path.join(SMALL, "part-0.parquet"))


def queries(spark):
    """Name -> a function that builds the query from scratch, the way a notebook cell,
    a test or an agent does (never re-collect one DataFrame: AQE would reuse its shuffles)."""
    o = lambda: spark.read.parquet(SMALL)
    by_store = Window.partitionBy("store").orderBy(F.desc("amount"))
    return {
        "group by": lambda: o().groupBy("store").agg(F.sum("amount")),
        "group by, order by": lambda: o().groupBy("store").agg(F.sum("amount")).orderBy("store"),
        "rank per store": lambda: o().withColumn("rank", F.row_number().over(by_store))
                                     .orderBy("store", "rank"),
        "distinct, group, order": lambda: o().select("store", "item").distinct()
                                             .groupBy("store").count().orderBy(F.desc("count")),
        "rollup, order by": lambda: o().rollup("store", "item").agg(F.sum("amount"))
                                       .orderBy("store", "item"),
    }


def exchanges(df):
    plan = df._jdf.queryExecution().executedPlan().toString().split("== Initial Plan ==")[0]
    return sum(1 for l in plan.splitlines() if "Exchange " in l and "ReusedExchange" not in l)


def timed(f):
    t = time.perf_counter()
    f()
    return (time.perf_counter() - t) * 1000


def median(xs):
    return round(st.median(xs), 1)


def emit(path, record):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "a") as fh:
        fh.write(json.dumps(record) + "\n")
    print(json.dumps(record), flush=True)
