"""pandas in and out of Spark with each version's defaults: createDataFrame(pdf) then toPandas().

  pandas_io.py <rows> <default|arrow> <results.jsonl>
"default" leaves spark.sql.execution.arrow.pyspark.enabled at the version's default.
"""
import sys
import numpy as np, pandas as pd
from common import *
n, mode, out = int(sys.argv[1]), sys.argv[2], sys.argv[3]
spark = session({"spark.sql.execution.arrow.pyspark.enabled": "true"} if mode == "arrow" else {})
rng = np.random.default_rng(1)
pdf = pd.DataFrame({"id": np.arange(n), "store": rng.integers(0, 50, n),
                    "amount": rng.random(n) * 100, "sku": rng.integers(0, 5000, n).astype(str)})
def roundtrip():
    back = spark.createDataFrame(pdf).toPandas()
    assert len(back) == n
roundtrip()
xs = [timed(roundtrip) for _ in range(5)]
emit(out, facts(spark, test="pandas_io", mode=mode, rows=n,
                arrow_conf=spark.conf.get("spark.sql.execution.arrow.pyspark.enabled"),
                median_ms=median(xs)))
