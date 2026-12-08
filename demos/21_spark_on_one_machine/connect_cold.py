"""A fresh client process against a Spark Connect server that is already running: time to import,
to a session, and to the first answer. The JVM lives in the server, so the client starts none.

  connect_cold.py <sc://host:port> <results.jsonl>
"""
import json, os, sys, time
t0 = time.perf_counter()
import pyspark
from pyspark.sql import SparkSession, functions as F
t1 = time.perf_counter()
url, out = sys.argv[1], sys.argv[2]
spark = SparkSession.builder.remote(url).getOrCreate()
t2 = time.perf_counter()
here = os.path.dirname(os.path.abspath(__file__))
rows = (spark.read.parquet(os.path.join(here, "data", "orders_1k.parquet"))
        .groupBy("store").agg(F.sum("amount")).orderBy("store").collect())
t3 = time.perf_counter()
rec = {"spark": pyspark.__version__, "test": "connect_cold", "import_ms": round((t1 - t0) * 1000),
       "session_ms": round((t2 - t1) * 1000), "first_query_ms": round((t3 - t2) * 1000),
       "total_ms": round((t3 - t0) * 1000), "rows": len(rows)}
open(out, "a").write(json.dumps(rec) + "\n"); print(json.dumps(rec))
