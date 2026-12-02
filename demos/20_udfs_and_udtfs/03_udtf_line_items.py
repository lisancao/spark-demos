"""One row in, many rows out: an order's items string becomes one row per line item."""
import re

import pyarrow as pa
import pyarrow.compute as pc
from pyspark.errors import AnalysisException
from pyspark.sql import functions as F
from pyspark.sql.functions import udtf, arrow_udtf

from kitchen import session, orders, operators

spark = session()
orders(spark)

# A Python UDTF is a class. eval() runs once per input row and yields any number of rows.
@udtf(returnType="qty int, dish string")
class LineItems:
    def eval(self, items: str):
        for part in items.split(";"):
            m = re.match(r"\s*(\d+)x\s+(.+?)\s*$", part)
            if m:  # a malformed item yields nothing, rather than a row of nulls
                yield int(m.group(1)), " ".join(m.group(2).split())

# Called directly, it's a table: here, one order's items.
LineItems(F.lit("2x Khao Soi; 1x Birria Tacos")).show()

# Registered, it joins against every order with LATERAL.
spark.udtf.register("line_items", LineItems)
q = spark.sql("""
  SELECT o.order_id, li.qty, li.dish
  FROM orders o, LATERAL line_items(o.items) li
  ORDER BY o.order_id
""")
q.show()
print(operators(q), "\n")

# A SQL table function can do the same with built-ins, and stays in the JVM.
spark.sql(r"""
  CREATE OR REPLACE TEMPORARY FUNCTION line_items_sql(items STRING)
  RETURNS TABLE (qty INT, dish STRING)
  RETURN SELECT CAST(regexp_extract(part, '(\\d+)x', 1) AS INT),
                regexp_replace(trim(regexp_extract(part, '\\d+x(.*)', 1)), ' +', ' ')
         FROM (SELECT explode(split(items, ';')) AS part)
""")
q2 = spark.sql("""
  SELECT o.order_id, li.qty, li.dish
  FROM orders o, LATERAL line_items_sql(o.items) li
  ORDER BY o.order_id
""")
print("SQL table function agrees:", q.collect() == q2.collect())
print(operators(q2))

# An Arrow UDTF (Spark 4.1+) gets a whole batch as a pyarrow RecordBatch and yields Arrow tables.
# It can't sit on the right of a LATERAL join, so it takes the orders as a TABLE argument
# and carries order_id through itself.
ITEM = r"^\s*(?P<qty>\d+)x\s+(?P<dish>.+?)\s*$"

@arrow_udtf(returnType="order_id int, qty int, dish string")
class LineItemsArrow:
    def eval(self, batch: pa.RecordBatch):
        parts = pc.split_pattern(batch.column("items"), ";")          # a list of parts per order
        ids = pc.take(batch.column("order_id"), pc.list_parent_indices(parts))
        m = pc.extract_regex(pc.list_flatten(parts), ITEM)            # null where a part doesn't match
        ok = pc.is_valid(m)
        yield pa.table({
            "order_id": pc.filter(ids, ok),
            "qty": pc.cast(pc.filter(m.field("qty"), ok), pa.int32()),
            "dish": pc.replace_substring_regex(pc.filter(m.field("dish"), ok), r"\s+", " "),
        })

spark.udtf.register("line_items_arrow", LineItemsArrow)
try:
    spark.sql("SELECT o.order_id, li.* FROM orders o, LATERAL line_items_arrow(o.items) li")
except AnalysisException as e:
    print("\nLATERAL with an Arrow UDTF:", str(e).splitlines()[0])
q3 = spark.sql("""
  SELECT * FROM line_items_arrow(TABLE(SELECT order_id, items FROM orders))
""")
print("Arrow UDTF agrees:",
      sorted(q.collect()) == sorted((r.order_id, r.qty, r.dish) for r in q3.collect()))
print(operators(q3))
