"""Local repartition (SPARK-57399, merged for 4.4, internal and experimental): stages hand rows
to each other through in-memory queues instead of shuffle files. Static settings, so one process
per mode.

  pipelined.py <off|on> <rows> <results.jsonl>
Uses spark.range because ordinary file scans have unknown width and stay on regular shuffles.
"""
import sys
from common import *
mode, n, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
conf = {"spark.sql.shuffle.partitions": "4"}   # group demand 4 + 4 + 4 <= 16 local slots
if mode == "on":
    conf.update({"spark.sql.shuffle.localPipelined.enabled": "true",
                 "spark.shuffle.manager.incremental":
                     "org.apache.spark.shuffle.local.pipelined.PipelinedChannelShuffleManager"})
spark = session(conf)
build = lambda: (spark.range(0, n, 1, 4).select((F.col("id") % 1000).alias("k"), F.col("id").alias("v"))
                 .groupBy("k").agg(F.sum("v").alias("s"), F.count("*").alias("c")))
# No orderBy: a range-partitioned sort samples its input in a separate job, and the plan stays regular.
df = build(); df.collect()                     # the final (post-AQE) plan exists after a run
plan = df._jdf.queryExecution().executedPlan().toString()
for _ in range(2): build().collect()
xs = [timed(lambda: build().collect()) for _ in range(9)]
emit(out, facts(spark, test="pipelined", mode=mode, rows=n, median_ms=median(xs),
                pipelined_exchanges=plan.count("isPipelined=true"), exchanges=plan.count("Exchange ")))
