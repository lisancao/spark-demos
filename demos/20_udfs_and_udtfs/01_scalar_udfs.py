"""One row in, one value out: the same dish-name cleanup five ways, and where each one runs."""
from typing import Iterator

import pyarrow as pa
import pyarrow.compute as pc
import pandas as pd
from pyspark.sql import functions as F
from pyspark.sql.functions import udf, pandas_udf, arrow_udf

from kitchen import session, orders, operators, top_expression

spark = session()
# The first dish on each order, quantity stripped: " Khao Soi", "  Birria   Tacos ".
df = orders(spark).select(
    "order_id", F.regexp_extract("items", r"^\d+x([^;]*)", 1).alias("first_item"))

# 1. Built-in functions: no UDF at all.
builtin = F.lower(F.regexp_replace(F.trim("first_item"), r"[^A-Za-z]+", "-"))

# 2. A SQL UDF: a named expression, inlined into the plan like a macro.
spark.sql("""
  CREATE OR REPLACE TEMPORARY FUNCTION slug_sql(s STRING) RETURNS STRING
  RETURN lower(regexp_replace(trim(s), '[^A-Za-z]+', '-'))
""")

# 3. A Python UDF: called once per row, in a Python worker.
@udf("string")
def slug_py(s):
    return "-".join(w for w in "".join(c if c.isalpha() else " " for c in s).lower().split())

# 4. A pandas UDF: called once per batch, gets a pandas Series.
@pandas_udf("string")
def slug_pandas(s: pd.Series) -> pd.Series:
    return s.str.strip().str.replace(r"[^A-Za-z]+", "-", regex=True).str.lower()

# 5. An Arrow UDF (Spark 4.1+): called once per batch, gets a pyarrow Array.
@arrow_udf("string")
def slug_arrow(s: pa.Array) -> pa.Array:
    return pc.utf8_lower(pc.replace_substring_regex(pc.utf8_trim_whitespace(s), r"[^A-Za-z]+", "-"))

variants = {
    "built-in":   builtin,
    "SQL UDF":    F.expr("slug_sql(first_item)"),
    "@udf":       slug_py("first_item"),
    "@pandas_udf": slug_pandas("first_item"),
    "@arrow_udf": slug_arrow("first_item"),
}
results = {}
for name, col in variants.items():
    q = df.select("order_id", col.alias("slug"))
    results[name] = [r.slug for r in q.orderBy("order_id").collect()]
    print(f"--- {name}\n{top_expression(q)}\n{operators(q)}\n")

print("slugs:", results["built-in"])
print("all five agree:", all(v == results["built-in"] for v in results.values()))

# What each batch decorator hands you for an int column with a null in it:
# pandas has no null for int64, so that batch arrives as float64; Arrow keeps int32.
@pandas_udf("string")
def pandas_type(s: pd.Series) -> pd.Series:
    return pd.Series([str(s.dtype)] * len(s))

@arrow_udf("string")
def arrow_type(s: pa.Array) -> pa.Array:
    return pa.array([str(s.type)] * len(s))

with_null = spark.sql("SELECT * FROM VALUES (1), (NULL), (3) AS t(x)").coalesce(1)
with_null.select("x", pandas_type("x").alias("pandas_udf gets"),
                 arrow_type("x").alias("arrow_udf gets")).show()

# The iterator form: setup runs once per task instead of once per batch.
@arrow_udf("string")
def slug_iter(batches: Iterator[pa.Array]) -> Iterator[pa.Array]:
    pattern = r"[^A-Za-z]+"  # a model or a client would be loaded here, once
    for s in batches:
        yield pc.utf8_lower(pc.replace_substring_regex(pc.utf8_trim_whitespace(s), pattern, "-"))

print("iterator form agrees:",
      [r.slug for r in df.select(slug_iter("first_item").alias("slug")).orderBy("order_id").collect()]
      == results["built-in"])
