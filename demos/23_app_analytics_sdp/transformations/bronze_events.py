"""App events from Kafka into an Iceberg streaming table. Each run reads what is new on the topic."""
import os

from pyspark import pipelines as dp
from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F

spark = SparkSession.active()

EVENT_SCHEMA = "event_id STRING, account_id BIGINT, user_id STRING, event_type STRING, occurred_at TIMESTAMP"


@dp.table
def bronze_events() -> DataFrame:
    return (
        spark.readStream.format("kafka")
        .option("kafka.bootstrap.servers", os.environ.get("KAFKA_BOOTSTRAP", "localhost:29392"))
        .option("subscribe", "app_events")
        .option("startingOffsets", "earliest")
        .load()
        .select(F.from_json(F.col("value").cast("string"), EVENT_SCHEMA).alias("e"))
        .select("e.*")
    )
