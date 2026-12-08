"""Example 3: pandas into Spark and back (Arrow is the default from Spark 4.2)."""
import time
import numpy as np, pandas as pd
from pyspark.sql import SparkSession, functions as F

spark = SparkSession.builder.master("local[*]").config("spark.ui.enabled", "false").getOrCreate()
print("arrow.pyspark.enabled =", spark.conf.get("spark.sql.execution.arrow.pyspark.enabled"))

rng = np.random.default_rng(7)
pdf = pd.DataFrame({"store": rng.integers(0, 8, 200_000), "amount": rng.random(200_000) * 100})

for run in ("first run (cold JVM)", "second run"):
    t = time.perf_counter()
    out = (spark.createDataFrame(pdf)
           .withColumn("with_tax", F.round(F.col("amount") * 1.13, 2))
           .toPandas())
    print(f"{run}: {len(out):,} rows in and out in {time.perf_counter() - t:.2f} s")
