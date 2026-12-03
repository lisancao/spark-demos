"""A UDTF whose output columns depend on its arguments, decided at analysis time."""
from pyspark.sql.functions import udtf
from pyspark.sql.types import StringType, StructType
from pyspark.sql.udtf import AnalyzeArgument, AnalyzeResult

from kitchen import session, orders

spark = session()
orders(spark)

# No returnType: analyze() works it out from the constant second argument.
@udtf
class NoteFields:
    @staticmethod
    def analyze(notes: AnalyzeArgument, keys: AnalyzeArgument) -> AnalyzeResult:
        schema = StructType()
        for key in keys.value.split(","):
            schema = schema.add(key, StringType())
        return AnalyzeResult(schema=schema)

    def eval(self, notes: str, keys: str):
        pairs = dict(p.split("=", 1) for p in (notes or "").split(";") if "=" in p)
        yield tuple(pairs.get(k) for k in keys.split(","))

spark.udtf.register("note_fields", NoteFields)
spark.sql("""
  SELECT o.order_id, n.*
  FROM orders o, LATERAL note_fields(o.notes, 'spice,allergy') n
  ORDER BY o.order_id
""").show()
spark.sql("""
  SELECT o.order_id, n.*
  FROM orders o, LATERAL note_fields(o.notes, 'allergy') n
  WHERE n.allergy IS NOT NULL
""").show()
