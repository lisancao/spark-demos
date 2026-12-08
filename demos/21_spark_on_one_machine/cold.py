"""One fresh process: how long until the session exists, and how long the first query takes.

  cold.py <off|on> <results.jsonl>
Run it several times; each run is a new Python process and a new JVM.
"""
import sys, time
t0 = time.perf_counter()
from common import *  # noqa: E402  (imports pyspark: part of what a user waits for)
mode, out = sys.argv[1], sys.argv[2]
conf = {FEATHER: "true"} if (mode == "on" and has_feather()) else {}
t1 = time.perf_counter()
spark = session(conf)
t2 = time.perf_counter()
make_small(spark)
t3 = time.perf_counter()
rows = queries(spark)["group by, order by"]().collect()
t4 = time.perf_counter()
emit(out, facts(spark, test="cold", feather=mode if has_feather() else "n/a",
                import_ms=round((t1 - t0) * 1000), session_ms=round((t2 - t1) * 1000),
                first_query_ms=round((t4 - t3) * 1000), rows=len(rows)))
