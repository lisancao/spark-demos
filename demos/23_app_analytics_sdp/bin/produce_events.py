"""Write data/events.jsonl to the Kafka topic app_events, one message per event.

This stands in for the app's own event producer. Keys are account ids, so one account's
events stay in order within a partition.
"""
import glob
import json
import os

from pyspark.sql import SparkSession
from pyspark.sql import functions as F

DEMO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP", "localhost:29392")

spark = (SparkSession.builder.master("local[2]").appName("produce-events")
         .config("spark.jars", ",".join(sorted(glob.glob(f"{DEMO}/jars/*.jar"))))
         .config("spark.ui.enabled", "false").getOrCreate())
spark.sparkContext.setLogLevel("ERROR")

events = spark.read.text(f"file://{DEMO}/data/events.jsonl")
(events.select(F.get_json_object("value", "$.account_id").alias("key"), "value")
 .write.format("kafka").option("kafka.bootstrap.servers", BOOTSTRAP).option("topic", "app_events").save())
print(json.dumps({"produced": events.count(), "topic": "app_events"}))
spark.stop()
