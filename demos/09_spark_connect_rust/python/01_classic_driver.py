"""Classic PySpark: the driver runs inside your Python process, which starts the JVM and talks to it over Py4J."""
import os

os.environ.pop("SPARK_REMOTE", None)  # Classic: a remote URL in the environment would turn this into Connect
from pyspark.sql import SparkSession

spark = SparkSession.builder.master("local[*]").getOrCreate()
jvm = spark._jvm  # Py4J's view of the JVM
print("java.version:", jvm.java.lang.System.getProperty("java.version"))

me = os.getpid()
jvm_pid = jvm.java.lang.ProcessHandle.current().pid()
parent = int(open(f"/proc/{jvm_pid}/stat").read().split(")")[1].split()[1])
print(f"python pid {me}, JVM pid {jvm_pid}, JVM parent {parent}")
print("PASS  the JVM is a child of this Python process" if parent == me else "FAIL  the JVM is not our child")
spark.stop()
