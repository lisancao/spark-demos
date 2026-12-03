# UDFs and UDTFs in Spark, in four languages

The runnable examples behind the post "An Idiot's Guide to UDFs and UDTFs in Spark". One
ghost kitchen's orders (`kitchen.py`, `sql/orders.sql`) go through every shape of
user-defined function Spark has, in PySpark, SQL, Scala and Java, and each example prints
the plan operator that runs it. Everything here ran on Spark 4.3.0; `output.txt` is the
output of the last full run.

```bash
bin/setup.sh                     # venv (pyspark==4.3.0) and jars/kitchen-udfs.jar (Java + Scala)
bin/run.sh 01_scalar_udfs.py     # any file below; bin/run.sh picks python, spark-submit or spark-sql
```

The JVM examples and `spark-sql` use a Spark 4.3.0 tarball (`SPARK_HOME`, default
`~/.local/opt/spark`); `bin/build.sh` compiles the Scala with the compiler in Spark's own
`jars/`, so there is nothing else to install.

| File | Shape | What it shows |
|---|---|---|
| `01_scalar_udfs.py` | one row in, one value out | the same cleanup as a built-in, a SQL UDF, `@udf`, `@pandas_udf` and `@arrow_udf`; the SQL UDF is inlined into the same plan as the built-in, the Python ones run in `ArrowEvalPython`; then what `@pandas_udf` and `@arrow_udf` receive for an int column with a null (`float64` against `int32`), and the iterator form of `@arrow_udf` |
| `02_aggregate_udfs.py` | many rows in, one value out | a geometric mean as a built-in expression, a grouped `@pandas_udf` and `@arrow_udf`; the built-in aggregates before the shuffle (`HashAggregate` twice), the Python ones after it (`ArrowAggregatePython`) |
| `03_udtf_line_items.py` | one row in, many rows out | a Python UDTF called directly and with `LATERAL`, then a SQL table function that gives the same rows from built-ins, then an `@arrow_udtf` over `TABLE(...)` (an Arrow UDTF can't be used with `LATERAL`; the script prints the error) |
| `04_udtf_table_arg.py` | a table in, a table out | a loyalty punch card over `TABLE(...) PARTITION BY customer ORDER BY ordered_on`, with state per customer and `terminate()`, as a `@udtf` and as an `@arrow_udtf` |
| `05_udtf_analyze.py` | a table whose columns depend on the call | `analyze()` builds the output schema from a constant argument |
| `06_java_udf_from_python.py` | cross-language | the Java UDF registered from PySpark with `registerJavaFunction`; no Python worker in the plan |
| `sql/udfs.sql` | SQL | `CREATE FUNCTION ... RETURN` scalar and `RETURNS TABLE` functions |
| `scala/KitchenScala.scala` | Scala | `udf`, an `Aggregator` through `udaf`, and line items with a UDF returning an array, exploded |
| `java/kitchen/*.java` | Java | `UDF1`, an `Aggregator`, and a Hive `GenericUDTF` (the JVM's only registered table function) |

## Gotchas found building this

- The Python workers must run the same Python minor version as the driver, or every UDF
  fails with `[PYTHON_VERSION_MISMATCH] Python in worker has different version: 3.12 than
  that in driver: 3.14`. `.python-version` pins 3.12 and `conf/spark-defaults.conf` sets
  `spark.pyspark.python` to the venv's interpreter.
- A Scala `Aggregator` defined in `spark-shell -i` failed on the executors with
  `NoClassDefFoundError: Could not initialize class $line14.$read$` (and, before that,
  `NotSerializableException` from a `Column` held in a REPL `val`). Compiled, it runs, so
  the Scala example is compiled into the jar.
- The Java table function is a Hive `GenericUDTF`, so the session needs
  `enableHiveSupport()`; `conf/hive-site.xml` keeps the Derby metastore under `data/`.
  Without Hive support, `CREATE TEMPORARY FUNCTION ... AS 'kitchen.LineItemsUDTF'` fails
  with `[NO_HANDLER_FOR_UDAF] No handler for UDAF 'kitchen.LineItemsUDTF'`, which names the
  wrong kind of function.

## Film

`film/` holds the storyboard and VHS tape for the post's recorded demo (film-demo skill).
