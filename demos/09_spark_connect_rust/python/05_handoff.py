"""The handoff: Spark reduces, the result arrives as Arrow, DuckDB and Polars read the same table in process."""
import os

import duckdb
import polars as pl
from pyspark.sql import SparkSession

spark = SparkSession.builder.remote(os.environ.get("SPARK_REMOTE", "sc://localhost:15002")).getOrCreate()
df = spark.range(1_000_000).selectExpr("id % 12 AS city", "CAST(id % 1000 AS DOUBLE) AS price")
tbl = df.toArrow()                                   # 1. a pyarrow.Table, from the Arrow batches
d = duckdb.sql("SELECT city, sum(price) AS s FROM tbl GROUP BY 1 ORDER BY 1").fetchall()   # 2. by variable name
out = pl.from_arrow(tbl)                             # 3. a Polars DataFrame, from the same Arrow
p = out.group_by("city").agg(pl.col("price").sum().alias("s")).sort("city").rows()
print("duckdb:", d[:3])
print("polars:", p[:3])
spark_total = df.groupBy().sum("price").collect()[0][0]
print("PASS  DuckDB and Polars agree with Spark" if d == p and abs(sum(s for _, s in d) - spark_total) < 1e-6 else "FAIL  mismatch")
