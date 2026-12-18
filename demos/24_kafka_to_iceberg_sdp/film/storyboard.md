# Film: demo 24 run from a fresh clone (terminal)

**Story.** One Apache Spark Declarative Pipelines (SDP) project takes order events from Kafka into a bronze Iceberg table, cleans them into silver, builds a gold revenue table, and proves the result by reading the tables back without Spark. The beats are the README's step-by-step section, in order, with every command and its real output.

**Tape:** `kafka_to_iceberg.tape`, chapter format (1280x720). **Needs:** a fresh clone of the demo, Java 17 or 21, uv, Maven 3.8 or later, Go 1.24 or later (for `local` services, which build MinIO from source), and port 15002 free. Nothing else is prepared before the take: beat 1 builds the venv, beat 2 downloads the jars, and beat 4 builds MinIO and resolves the Kafka and REST catalog classpaths.

## Beats

VO lines are drafts, checked against the code.

| beat | shows | VO |
|---|---|---|
| `setup` | `bin/setup.sh` builds .venv | Draft: One Python environment: PySpark with the pipelines extra, plus PyIceberg and DuckDB to read the results without Spark. |
| `jars` | `bin/fetch_jars.sh`, six jars with their SHA-1 | Draft: Spark needs the Iceberg runtime, the AWS bundle that writes to S3, and the Kafka connector. Each jar is checked against its published checksum. |
| `data` | `bin/generate.py` counts | Draft: The orders come from a fixed seed. Some are test orders and some are sent twice, and the expected gold table is computed in plain Python. |
| `services` | `bin/services.sh local up` | Draft: Kafka, MinIO for the data files, and an Iceberg REST catalog. |
| `orders` | 1248 messages produced, namespace `shop` | Draft: The orders go to Kafka. The namespace is created before the first run. |
| `bronze` | `bronze_orders.py` from `@dp.table` | Draft: Bronze is a streaming table. It keeps every Kafka message as it arrived. |
| `silvergold` | `silver_orders.sql`, `gold_daily_revenue.sql` | Draft: Silver parses the JSON, drops test orders and replays. Gold is orders and revenue per day. Both are SQL materialized views. |
| `run` | dry-run, then three flows COMPLETED | Draft: Dry-run checks the graph. The run reads Kafka into bronze, then refreshes silver and gold. |
| `readback` | every table ok, DuckDB top days | Draft: PyIceberg reads the tables from MinIO without Spark, and DuckDB queries the same gold table. Every count and every day matches. |
| `down` | services stop | Draft: Stop the services. |

## What has to be readable

- The six jar names and `ok` in `jars`.
- `messages=1248 orders=1200 replayed=48 test=61` in `data`.
- Each `Flow lake.shop.<table> has COMPLETED.` and `Run is COMPLETED.` in `run`.
- Each `ok` line, the `s3://warehouse/...` location and `read-back passed` in `readback`.

## Not filmed here

The Compose path (`bin/demo.sh`), which CI runs. Title cards and the pipeline diagram.
