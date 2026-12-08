"""Example 2: a PySpark test suite set up for one machine (Spark 4.3).

    pytest -q examples/test_orders.py
"""
import pandas as pd
import pytest
from pyspark.sql import SparkSession, functions as F


@pytest.fixture(scope="session")
def spark():
    spark = (SparkSession.builder.master("local[*]")
             .config("spark.ui.enabled", "false")
             .config("spark.sql.optimizer.singleTaskExecution.enabled", "true")
             .config("spark.sql.shuffle.partitions", "16")
             .getOrCreate())
    yield spark
    spark.stop()


def daily_totals(orders):
    """The code under test: revenue per store per day, largest first."""
    return (orders.groupBy("store", "day")
            .agg(F.sum("amount").alias("revenue"), F.countDistinct("item").alias("items"))
            .orderBy("store", F.desc("revenue")))


@pytest.mark.parametrize("store", range(50))
def test_daily_totals(spark, store):
    # Build fixtures from pandas: through Arrow they become a LocalRelation,
    # which single-task execution can run as one task.
    pdf = pd.DataFrame({"store": [store] * 6, "day": [1, 1, 1, 2, 2, 3],
                        "item": ["a", "b", "a", "c", "c", "a"],
                        "amount": [10.0, 5.0, 2.5, 7.0, 1.0, 3.0]})
    got = daily_totals(spark.createDataFrame(pdf)).collect()
    assert [(r.day, r.revenue, r.items) for r in got] == [(1, 17.5, 2), (2, 8.0, 1), (3, 3.0, 1)]
