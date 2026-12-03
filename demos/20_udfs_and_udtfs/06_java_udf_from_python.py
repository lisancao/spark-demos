"""A JVM UDF called from PySpark: written in Java, registered by name, no Python worker at run time.

Needs jars/kitchen-udfs.jar (bin/build.sh).
"""
from pyspark.sql import functions as F

from kitchen import session, orders, operators

spark = session(**{"spark.jars": "jars/kitchen-udfs.jar"})
df = orders(spark)

spark.udf.registerJavaFunction("slug_java", "kitchen.Slug", "string")
q = df.select("order_id", F.expr(r"slug_java(regexp_extract(items, '^\\d+x([^;]*)', 1))").alias("slug"))
print([r.slug for r in q.orderBy("order_id").collect()])
print(operators(q))
