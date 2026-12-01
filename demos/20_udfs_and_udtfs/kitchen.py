"""The ghost kitchen's orders, shared by every example, and a plan printer."""
import datetime as dt
import re

from pyspark.sql import SparkSession

ORDERS = [
    # order_id, customer, ordered_on, items, notes, total
    (1001, "ana",   dt.date(2026, 11, 2),  "2x Khao Soi; 1x Birria Tacos", "spice=hot;allergy=peanut", 46.50),
    (1002, "ana",   dt.date(2026, 11, 9),  "1x Pad See Ew",                "spice=mild",               15.00),
    (1003, "bo",    dt.date(2026, 11, 3),  "3x Birria Tacos; 2x Horchata", "allergy=dairy",            54.00),
    (1004, "ana",   dt.date(2026, 11, 20), "4x Khao Soi",                  "spice=hot",                66.00),
    (1005, "bo",    dt.date(2026, 12, 28), "2x Pad See Ew; 1x Horchata",   None,                       35.50),
    (1006, "chidi", dt.date(2026, 11, 5),  "1x  Birria   Tacos ",          "spice=medium",             14.00),
    (1007, "ana",   dt.date(2026, 11, 27), "5x Horchata",                  None,                       25.00),
]
SCHEMA = "order_id int, customer string, ordered_on date, items string, notes string, total double"


def session(**conf):
    b = SparkSession.builder.appName("udfs-and-udtfs")
    for k, v in conf.items():
        b = b.config(k, v)
    return b.getOrCreate()


def orders(spark):
    df = spark.createDataFrame(ORDERS, SCHEMA)
    df.createOrReplaceTempView("orders")
    return df


# Plan bookkeeping that doesn't change what the query does.
HIDDEN = {"AdaptiveSparkPlan", "Final", "Initial", "ResultQueryStage", "AQEShuffleRead",
          "ShuffleQueryStage", "ColumnarToRow", "InputAdapter", "WholeStageCodegen"}


def top_expression(df):
    """The optimized plan's top Project, with the #ids stripped: what the optimizer sees."""
    line = df._jdf.queryExecution().optimizedPlan().toString().splitlines()[0]
    return re.sub(r"#\d+", "", line)


def operators(df):
    """The executed plan's operators, one per line, without the attribute noise."""
    plan = df._jdf.queryExecution().executedPlan().toString()
    final = plan.split("== Initial Plan ==")[0]
    out = []
    for line in final.splitlines():
        m = re.match(r"^([\s:+\-!]*)(\*\(\d+\)\s*)?!?([A-Za-z]+)", line)
        if not m or m.group(3) in HIDDEN:
            continue
        out.append("  " * len(out) + m.group(3))
    return "\n".join(out)
