"""A fresh Python process that asks for a local Spark session the Spark Connect way, with
SPARK_LOCAL_CONNECT_REUSE=1 (SPARK-57787, 4.3): the first process starts a persistent local
Connect server; every later process reconnects to it.

  SPARK_LOCAL_CONNECT_REUSE=1 reuse_cold.py <results.jsonl>
"""
import json, os, sys, time
t0 = time.perf_counter()
import pyspark
from pyspark.sql import SparkSession, functions as F
t1 = time.perf_counter()
spark = SparkSession.builder.remote("local[*]").getOrCreate()
t2 = time.perf_counter()
here = os.path.dirname(os.path.abspath(__file__))
rows = (spark.read.parquet(os.path.join(here, "data", "orders_1k.parquet"))
        .groupBy("store").agg(F.sum("amount")).orderBy("store").collect())
t3 = time.perf_counter()
rec = {"spark": pyspark.__version__, "test": "reuse_cold",
       "reuse": os.environ.get("SPARK_LOCAL_CONNECT_REUSE", "0"),
       "import_ms": round((t1 - t0) * 1000), "session_ms": round((t2 - t1) * 1000),
       "first_query_ms": round((t3 - t2) * 1000), "total_ms": round((t3 - t0) * 1000), "rows": len(rows)}
open(sys.argv[1], "a").write(json.dumps(rec) + "\n"); print(json.dumps(rec))
