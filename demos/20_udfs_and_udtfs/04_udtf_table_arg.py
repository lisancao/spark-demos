"""A table in, a table out: a loyalty punch card that keeps state per customer.

Every dish earns a stamp, ten stamps earn a free dish, and stamps expire after 30 days
without an order. The expiry makes it path-dependent, which is what a UDTF over a
partitioned, ordered TABLE argument is for.
"""
import re

import pyarrow as pa
from pyspark.sql.functions import udtf, arrow_udtf

from kitchen import session, orders, operators

spark = session()
orders(spark)

@udtf(returnType="customer string, on_date date, event string, stamps int")
class PunchCard:
    def __init__(self):
        # One instance per partition: this state lives for one customer's orders.
        self.customer, self.stamps, self.last = None, 0, None

    def eval(self, row):
        self.customer = row["customer"]
        if self.last and (row["ordered_on"] - self.last).days > 30:
            yield self.customer, row["ordered_on"], "expired", self.stamps
            self.stamps = 0
        self.stamps += sum(int(n) for n in re.findall(r"(\d+)x", row["items"]))
        self.last = row["ordered_on"]
        while self.stamps >= 10:
            self.stamps -= 10
            yield self.customer, row["ordered_on"], "free dish", 10

    def terminate(self):
        # Runs once after the partition's last row.
        yield self.customer, self.last, "balance", self.stamps

spark.udtf.register("punch_card", PunchCard)
q = spark.sql("""
  SELECT * FROM punch_card(
    TABLE(SELECT customer, ordered_on, items FROM orders)
    PARTITION BY customer
    ORDER BY ordered_on)
  ORDER BY customer, on_date, event DESC
""")
q.show()
print(operators(q))

# The Arrow version (Spark 4.1+): still one instance per customer, but eval() gets that
# customer's rows as a pyarrow RecordBatch (ordered) and yields an Arrow table.
@arrow_udtf(returnType="customer string, on_date date, event string, stamps int")
class PunchCardArrow:
    def __init__(self):
        self.customer, self.stamps, self.last = None, 0, None

    def eval(self, batch: pa.RecordBatch):
        out = []
        for row in batch.to_pylist():  # the rule depends on the previous order, so it loops
            self.customer = row["customer"]
            if self.last and (row["ordered_on"] - self.last).days > 30:
                out.append((self.customer, row["ordered_on"], "expired", self.stamps))
                self.stamps = 0
            self.stamps += sum(int(n) for n in re.findall(r"(\d+)x", row["items"]))
            self.last = row["ordered_on"]
            while self.stamps >= 10:
                self.stamps -= 10
                out.append((self.customer, row["ordered_on"], "free dish", 10))
        if out:
            yield events(out)

    def terminate(self):
        yield events([(self.customer, self.last, "balance", self.stamps)])

def events(rows):
    customer, on_date, event, stamps = zip(*rows)
    return pa.table({"customer": customer, "on_date": on_date, "event": event,
                     "stamps": pa.array(stamps, pa.int32())})

spark.udtf.register("punch_card_arrow", PunchCardArrow)
q2 = spark.sql("""
  SELECT * FROM punch_card_arrow(
    TABLE(SELECT customer, ordered_on, items FROM orders)
    PARTITION BY customer
    ORDER BY ordered_on)
  ORDER BY customer, on_date, event DESC
""")
print("Arrow UDTF agrees:", q.collect() == q2.collect())
print(operators(q2))
