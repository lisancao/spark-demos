# Film: UDFs and UDTFs in Spark, one shape at a time (terminal)

**Story.** Every user-defined function in Spark is one of four shapes (a row to a value,
rows to a value, a row to rows, a table to a table), and the plan shows where each one
runs. The film opens each example on its function and runs it beside the code, in the
post's order: scalar five ways, aggregate, a UDTF, a UDTF over a partitioned table, a UDTF
that picks its own columns, then the same shapes in Scala and SQL. VO lines are drafts
written from the post and checked against the code and `output.txt`.

**Tape:** `udfs_udtfs.tape`. **Needs:** `bin/setup.sh` run (venv and `jars/kitchen-udfs.jar`),
a Spark 4.3.0 tarball at `$SPARK_HOME` (default `~/.local/opt/spark`).

## Beats

| beat | shows | VO | zoom |
|---|---|---|---|
| `scalar` | `01_scalar_udfs.py` on the five variants, `:Run` beside it; the plans, then `all five agree: True` | Draft: The same cleanup, five ways. The built-in and the SQL function compile to the same plan, because a SQL function is inlined like a macro. The three Python versions all show up as ArrowEvalPython: a separate Python worker, fed in Arrow batches. | |
| `aggregate` | `02_aggregate_udfs.py` on the two Python aggregates, `:Run` | Draft: Many rows in, one value out. The built-in aggregates on each side of the shuffle. The Python ones can't merge partial results, so every row crosses the shuffle and the whole group lands in one call. | |
| `udtf` | `03_udtf_line_items.py` on `class LineItems`, `:Run` | Draft: A table function. eval runs once per order and yields a row per line item, joined back with LATERAL. The SQL table function gets the same rows with built-ins, and never leaves the JVM. | |
| `table_arg` | `04_udtf_table_arg.py` on `PunchCard`, `:Run` | Draft: Now a whole table goes in. PARTITION BY gives each customer their own instance, ORDER BY sorts their orders, and terminate writes the balance. Stamps that expire are path-dependent, which is exactly what a window function is bad at. | |
| `analyze` | `05_udtf_analyze.py` on `analyze`, `:Run` | Draft: And a table function whose columns depend on how you call it. analyze runs at planning time and builds the schema from the keys you ask for. | |
| `scala` | `scala/KitchenScala.scala` on the `Aggregator` and the exploded UDF, `:Run` | Draft: In Scala the same functions run inside the executor's JVM. There's an Aggregator for the geometric mean, but no table function API at all, so line items are a UDF returning an array, exploded. | |
| `sql` | `sql/udfs.sql`, `:Run` | Draft: And in SQL, a scalar function and a table function, both written as plain queries the optimizer can see straight through. | |

## What has to be readable

- `scalar`: the `Project [...]` lines for built-in and SQL UDF; `ArrowEvalPython`; `all five agree: True`.
- `aggregate`: `HashAggregate` twice for the built-in; `ArrowAggregatePython` for the Python ones.
- `udtf`: the line-items table; `ArrowEvalPythonUDTF`; `SQL table function agrees: True`; `Generate`.
- `table_arg`: ana's `free dish` row, bo's `expired` row, a `balance` row per customer.
- `analyze`: the `spice`/`allergy` columns, then the `allergy`-only table.
- `scala`: the geomean table and `Generate explode(UDF(items))`.
- `sql`: the slugs and the line items.

## Not filmed here

Title cards, the post's diagrams, the Java example (same output as Scala, plus a
`HiveGenericUDTF` in its plan; see `output.txt`).
