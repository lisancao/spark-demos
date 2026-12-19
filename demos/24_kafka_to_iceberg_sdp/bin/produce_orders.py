"""Send data/orders.jsonl to the Kafka topic `orders`, one message per line, keyed by order id.

This stands in for the shop's order service.
"""
import glob
import json
import os

from pyspark.sql import SparkSession
from pyspark.sql import functions as F

DEMO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOOTSTRAP = os.environ.get("KAFKA_BOOTSTRAP", "localhost:29392")

spark = (SparkSession.builder.master("local[1]").appName("produce-orders")
         .config("spark.jars", ",".join(sorted(glob.glob(f"{DEMO}/jars/*.jar"))))
         .config("spark.ui.enabled", "false").getOrCreate())
spark.sparkContext.setLogLevel("ERROR")

messages = spark.read.text(f"file://{DEMO}/data/orders.jsonl")
(messages.select(F.get_json_object("value", "$.order_id").alias("key"), "value")
 .write.format("kafka").option("kafka.bootstrap.servers", BOOTSTRAP).option("topic", "orders").save())
print(json.dumps({"produced": messages.count(), "topic": "orders"}))
spark.stop()
