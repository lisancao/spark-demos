"""Feather's Arrow-native cache (SPARK-57268, 4.3) against the default cache serializer.
Static setting, so one process each.   cache.py <default|arrow> <results.jsonl>
Times an aggregation over 2M cached rows and a full toArrow() of them (compression off, the default).
"""
import sys
from common import *
ser, out = sys.argv[1], sys.argv[2]
SER = {"default": "org.apache.spark.sql.execution.columnar.DefaultCachedBatchSerializer",
       "arrow": "org.apache.spark.sql.execution.columnar.ArrowCachedBatchSerializer"}[ser]
spark = session({"spark.sql.cache.serializer": SER})
df = spark.range(2_000_000).select(
    F.col("id"), (F.col("id") % 50).alias("store"),
    F.concat(F.lit("sku-"), (F.col("id") % 5000).cast("string")).alias("sku"),
    F.round(F.rand(3) * 100, 2).alias("amount")).cache()
build = timed(df.count)
size = sum(r.memSize() for r in spark.sparkContext._jsc.sc().getRDDStorageInfo())
def med(f, n):
    f()
    return median([timed(f) for _ in range(n)])
agg = med(lambda: df.groupBy("store").agg(F.sum("amount")).collect(), 15)
arrow = med(lambda: df.toArrow(), 7)
emit(out, facts(spark, test="cache", serializer=ser, build_ms=round(build),
                cached_mb=round(size / 2**20, 1), agg_ms=agg, toArrow_ms=arrow))
