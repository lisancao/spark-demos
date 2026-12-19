"""Snapshot the app's Postgres tables into Iceberg, one materialized view per table.

Point APP_DB_URL at a read replica, not the primary: a JDBC snapshot reads the whole table.
"""
import os

from pyspark import pipelines as dp
from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F

# Spark 4.2+ also injects `spark` into pipeline files; this line keeps the file working on 4.1.
spark = SparkSession.active()


def postgres_table(name: str) -> DataFrame:
    return (
        spark.read.format("jdbc")
        # Name the driver: with the jar on spark.jars, java.sql.DriverManager alone can't find it.
        .option("driver", "org.postgresql.Driver")
        .option("url", os.environ.get("APP_DB_URL", "jdbc:postgresql://localhost:55432/app"))
        .option("dbtable", name)
        .option("user", os.environ.get("APP_DB_USER", "app_reader"))
        .option("password", os.environ.get("APP_DB_PASSWORD", "app_reader"))
        .load()
    )


# Explicit casts: Postgres `integer` arrives as INT, and a later run with wider values would
# not fit the Iceberg column (SPARK-62751). Bronze fixes the types once.
@dp.materialized_view
def bronze_accounts() -> DataFrame:
    return postgres_table("public.accounts").select(
        F.col("id").cast("bigint").alias("account_id"),
        F.col("name").alias("account_name"),
        "plan",
        F.col("created_at").cast("timestamp").alias("created_at"),
    )


@dp.materialized_view
def bronze_subscriptions() -> DataFrame:
    return postgres_table("public.subscriptions").select(
        F.col("id").cast("bigint").alias("subscription_id"),
        F.col("account_id").cast("bigint").alias("account_id"),
        "product",
        F.col("monthly_amount").cast("decimal(10,2)").alias("monthly_amount"),
        "status",
    )
