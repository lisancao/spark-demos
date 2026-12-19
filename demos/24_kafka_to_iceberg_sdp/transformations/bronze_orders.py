"""Bronze: every Kafka message on the `orders` topic, as received, in an Iceberg streaming table.

Bronze keeps the raw payload, so silver can be rebuilt later without going back to Kafka.
Each run reads what is new on the topic.

It writes only string, bigint and timestamp columns. Kafka's int columns (partition,
timestampType) are not selected, so no TINYINT or SMALLINT column reaches Iceberg (SPARK-62751).
"""
import os

from pyspark import pipelines as dp
from pyspark.sql import DataFrame, SparkSession
from pyspark.sql import functions as F

spark = SparkSession.active()
KAFKA_BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP", "localhost:29392")


@dp.table
def bronze_orders() -> DataFrame:
    return (
        spark.readStream.format("kafka")
        .option("kafka.bootstrap.servers", KAFKA_BOOTSTRAP)
        .option("subscribe", "orders")
        .option("startingOffsets", "earliest")
        .load()
        .select(
            F.col("key").cast("string").alias("order_key"),
            F.col("value").cast("string").alias("payload"),
            F.col("offset").alias("kafka_offset"),
            F.col("timestamp").alias("ingested_at"),
        )
    )
