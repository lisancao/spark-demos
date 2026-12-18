"""On Connect the server resolves names, so a typo fails at the first action or schema request, not on the line."""
import logging
import os

logging.disable(logging.CRITICAL)  # the client also logs the server error; the print below is enough

from pyspark.errors import AnalysisException
from pyspark.sql import SparkSession

spark = SparkSession.builder.remote(os.environ.get("SPARK_REMOTE", "sc://localhost:15002")).getOrCreate()
df = spark.range(10).select("idd")  # no error: the client cannot check the name
print("select returned:", type(df).__name__)
try:
    df.columns
    print("FAIL  df.columns did not raise")
except AnalysisException as e:
    print("df.columns raised:", str(e).splitlines()[0].split(" SQLSTATE")[0])
    print("PASS  the error comes from the server, at the first request for the schema")
