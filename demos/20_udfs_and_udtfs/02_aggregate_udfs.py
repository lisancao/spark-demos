"""Many rows in, one value out: a geometric mean of order totals per customer."""
import math

import pandas as pd
import pyarrow as pa
import pyarrow.compute as pc
from pyspark.sql import functions as F
from pyspark.sql.functions import pandas_udf, arrow_udf

from kitchen import session, orders, operators

spark = session()
df = orders(spark)

# Built-in: exp(avg(ln(x))) is the same number, no Python involved.
builtin = F.exp(F.avg(F.ln("total")))

# A grouped-aggregate pandas UDF: the whole group's column arrives as one Series.
@pandas_udf("double")
def geomean_pandas(totals: pd.Series) -> float:
    return math.exp(totals.map(math.log).mean())

# The Arrow version (Spark 4.1+): the group arrives as one pyarrow Array.
@arrow_udf("double")
def geomean_arrow(totals: pa.Array) -> float:
    return math.exp(pc.mean(pc.ln(totals)).as_py())

for name, agg in {"built-in": builtin, "@pandas_udf": geomean_pandas("total"),
                  "@arrow_udf": geomean_arrow("total")}.items():
    q = df.groupBy("customer").agg(F.round(agg, 2).alias("geomean")).orderBy("customer")
    print(f"--- {name}: {[(r.customer, r.geomean) for r in q.collect()]}")
    print(operators(q), "\n")
