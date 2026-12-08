"""The guided version of the benchmark: one step at a time, small enough to read on screen.

  python tour.py plan       a small query's plan and time, single-task execution off, then on
  python tour.py suite      a tiny test suite, fixtures from a list and from pandas, off and on
  python tour.py pipelined  local repartition on a master build: the plan and the time
  python tour.py ladder     the measured results from every version, as one table

Run it through ./run.sh so it picks the right Spark, e.g. ./run.sh 4.3.0 17 tour.py plan
"""
import json, os, random, sys
from common import *

step = sys.argv[1] if len(sys.argv) > 1 else "plan"


def plan():
    spark = session()
    make_small(spark)
    q = queries(spark)["distinct, group, order"]
    print(f"Spark {version()}: distinct, group by, order by over 1,000 rows\n")
    for flag in ("false", "true"):
        spark.conf.set(FEATHER, flag)
        df = q()
        df.collect()
        print(f"singleTaskExecution={flag}: {exchanges(df)} exchanges in the plan")
        for _ in range(5): q().collect()
        ms = median([timed(lambda: q().collect()) for _ in range(20)])
        print(f"  median of 20 fresh runs: {ms} ms\n")


def suite():
    import pandas as pd
    spark = session()
    print(f"Spark {version()}: 50 tiny DataFrames, each grouped, counted and sorted\n")
    def case(i, source):
        rnd = random.Random(i)
        rows = [(rnd.randrange(5), rnd.randrange(100)) for _ in range(rnd.randrange(5, 50))]
        df = (spark.createDataFrame(pd.DataFrame(rows, columns=["k", "v"]).astype("int32"))
              if source == "pandas" else spark.createDataFrame(rows, "k int, v int"))
        df.groupBy("k").agg(F.countDistinct("v")).orderBy("k").collect()
    legs = [(src, flag) for src in ("list", "pandas") for flag in ("false", "true")]
    for source, flag in legs:                      # warm every leg first, so none pays for JIT
        spark.conf.set(FEATHER, flag)
        for i in range(20): case(-1 - i, source)
    for source, flag in legs:
        spark.conf.set(FEATHER, flag)
        s = timed(lambda: [case(i, source) for i in range(50)]) / 1000
        print(f"fixtures from a {source:6}  singleTaskExecution={flag:5}  {s:4.1f} s")


def pipelined():
    conf = {"spark.sql.shuffle.partitions": "4",
            "spark.sql.shuffle.localPipelined.enabled": "true",
            "spark.shuffle.manager.incremental":
                "org.apache.spark.shuffle.local.pipelined.PipelinedChannelShuffleManager"}
    spark = session(conf)
    df = (spark.range(0, 10_000_000, 1, 4).select((F.col("id") % 1000).alias("k"))
          .groupBy("k").count())
    df.collect()
    print(f"Spark {version()}: 10M rows grouped by 1,000 keys, local repartition on\n")
    for line in df._jdf.queryExecution().executedPlan().toString().splitlines():
        if "Exchange" in line:
            print(line.strip()[:110])


def ladder():
    """Print the medians from results/ as one table (no Spark needed)."""
    from summarize import table
    print(table())


{"plan": plan, "suite": suite, "pipelined": pipelined, "ladder": ladder}[step]()
