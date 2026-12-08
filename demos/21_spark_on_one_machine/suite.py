"""A test suite's worth of tiny DataFrames: build, aggregate, sort, collect, N times.

  suite.py <off|on> <list|pandas> <cases> <results.jsonl>
"""
import random, sys
import pandas as pd
from common import *
mode, source, n, out = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
spark = session({FEATHER: "true"} if (mode == "on" and has_feather()) else {})

def case(i):
    rnd = random.Random(i)
    rows = [(rnd.randrange(5), rnd.randrange(100)) for _ in range(rnd.randrange(5, 50))]
    if source == "pandas":          # Arrow path: the plan's leaf is a LocalRelation
        df = spark.createDataFrame(pd.DataFrame(rows, columns=["k", "v"]).astype("int32"))
    else:                           # classic PySpark: pickled into an RDD, a LogicalRDD leaf
        df = spark.createDataFrame(rows, "k int, v int")
    return (df.groupBy("k").agg(F.sum("v").alias("s"), F.countDistinct("v").alias("d"))
              .orderBy("k").collect())

for i in range(10): case(-1 - i)   # warm-up
total = timed(lambda: [case(i) for i in range(n)])
emit(out, facts(spark, test="suite", source=source, feather=mode if has_feather() else "n/a",
                arrow_conf=spark.conf.get("spark.sql.execution.arrow.pyspark.enabled"),
                cases=n, total_ms=round(total), per_case_ms=round(total / n, 1)))
