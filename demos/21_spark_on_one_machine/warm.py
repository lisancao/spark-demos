"""Warm latency of small queries over a 1,000-row Parquet file, rebuilt before every run.

  warm.py <reps> <results.jsonl>
On 4.3 and later, Feather's single-task execution alternates off and on rep by rep.
"""
import sys
from common import *
reps, out = int(sys.argv[1]), sys.argv[2]
spark = session()
make_small(spark)
modes = ["off", "on"] if has_feather() else ["off"]
setf = lambda m: has_feather() and spark.conf.set(FEATHER, "true" if m == "on" else "false")
for name, build in queries(spark).items():
    t, ex = {m: [] for m in modes}, {}
    for m in modes:
        setf(m)
        for _ in range(5): build().collect()          # warm-up: JIT, codegen, file listing cache
        ex[m] = exchanges(build())
    for _ in range(reps):
        for m in modes:
            setf(m)
            t[m].append(timed(lambda: build().collect()))
    for m in modes:
        emit(out, facts(spark, test="warm", query=name, feather=m if has_feather() else "n/a",
                        exchanges=ex[m], median_ms=median(t[m]), reps=reps))
setf("off")
emit(out, facts(spark, test="warm", query="SELECT 1", feather="n/a", exchanges=0,
                median_ms=median([timed(lambda: spark.sql("SELECT 1").collect()) for _ in range(reps)]),
                reps=reps))
