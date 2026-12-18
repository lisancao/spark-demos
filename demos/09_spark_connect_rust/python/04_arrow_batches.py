"""Results come back as Arrow batches: at most maxRecordsPerBatch rows each, never across two partitions."""
import os

from pyspark.sql import SparkSession

spark = SparkSession.builder.remote(os.environ.get("SPARK_REMOTE", "sc://localhost:15002")).getOrCreate()
df = spark.range(0, 1_700_000, 1, 8)          # 1.7M rows in 8 partitions of 212,500
tbl = df.toArrow()
batches = tbl.to_batches()
cap = spark.conf.get("spark.sql.execution.arrow.maxRecordsPerBatch")
print("batches:", len(batches))
print("largest batch:", max(b.num_rows for b in batches))
print("maxRecordsPerBatch:", cap)
expect = 8 * -(-212_500 // int(cap))         # each partition splits on its own: 8 x 22
print(f"PASS  8 partitions x 22 = {expect}" if len(batches) == expect else f"FAIL  expected {expect}")
