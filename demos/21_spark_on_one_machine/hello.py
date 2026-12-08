"""One question from a brand-new Python process, the Spark Connect way.
With SPARK_LOCAL_CONNECT_REUSE=1 (Spark 4.3) the first run starts a local Connect server and
every later run reconnects to it."""
import os, time
t0 = time.perf_counter()
from pyspark.sql import SparkSession, functions as F
spark = SparkSession.builder.remote("local[*]").getOrCreate()
rows = (spark.read.parquet(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data", "orders_1k.parquet"))
        .groupBy("store").agg(F.round(F.sum("amount"), 2).alias("total")).orderBy("store").collect())
print(f"{len(rows)} stores, first answer after {time.perf_counter() - t0:.2f} s")
