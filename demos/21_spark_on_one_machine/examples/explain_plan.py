"""Example 1: what single-task execution does to a small query's plan (Spark 4.3)."""
import os
from pyspark.sql import SparkSession, functions as F

spark = SparkSession.builder.master("local[*]").config("spark.ui.enabled", "false").getOrCreate()
orders = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data", "orders_1k.parquet")

def stores_by_item_count():
    return (spark.read.parquet(orders)
            .select("store", "item").distinct()
            .groupBy("store").count()
            .orderBy(F.desc("count")))

for flag in ("false", "true"):
    spark.conf.set("spark.sql.optimizer.singleTaskExecution.enabled", flag)
    df = stores_by_item_count()
    df.collect()
    print(f"--- singleTaskExecution.enabled={flag}")
    df.explain()
