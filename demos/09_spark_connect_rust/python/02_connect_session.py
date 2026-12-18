"""Spark Connect: one line changes, and the driver moves into a long-running server. No JVM in this process."""
import os
import subprocess

from pyspark.sql import SparkSession

remote = os.environ.get("SPARK_REMOTE", "sc://localhost:15002")
spark = SparkSession.builder.remote(remote).getOrCreate()
print(type(spark))
print("Spark", spark.version, "at", remote)

children = subprocess.run(["ps", "--ppid", str(os.getpid()), "-o", "comm="], capture_output=True, text=True).stdout.split()
children = [c for c in children if c != "ps"]   # the ps call itself
print("child processes:", children or "none")
print("PASS  no Java child process" if "java" not in children else "FAIL  a JVM runs inside this process tree")
