"""A table in, a table out: a loyalty punch card that keeps state per customer.

Every dish earns a stamp, ten stamps earn a free dish, and stamps expire after 30 days
without an order. The expiry makes it path-dependent, which is what a UDTF over a
partitioned, ordered TABLE argument is for.
"""
import re

from pyspark.sql.functions import udtf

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
