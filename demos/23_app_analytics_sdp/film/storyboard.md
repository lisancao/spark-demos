# Film: demo 23 run from a fresh clone (terminal)

**Story.** One Apache Spark Declarative Pipelines (SDP) project takes an app's Postgres tables and Kafka events into Iceberg, builds daily active users and MRR, and proves the numbers by reading the tables back without Spark. The beats are the README's step-by-step section, in order, with every command and its real output.

**Tape:** `app_analytics.tape`, chapter format (1280x720). **Needs:** a fresh clone of the demo, Java 17 or 21, uv, Maven and a PostgreSQL server install (for `local` services), and port 15002 free. Nothing else is prepared before the take: beat 1 builds the venv and beat 2 downloads the jars.

## Beats

VO lines are drafts, checked against the code.

| beat | shows | VO |
|---|---|---|
| `setup` | `bin/setup.sh` builds .venv | Draft: One Python environment: PySpark with the pipelines extra, and PyIceberg to check the results. |
| `jars` | `bin/fetch_jars.sh`, six jars with their SHA-1 | Draft: Spark needs the Iceberg runtime, the Kafka connector and the Postgres driver. Each jar is checked against its published checksum. |
| `data` | `bin/generate.py` counts | Draft: The app data comes from a fixed seed, and the expected metrics are computed in plain Python, so the run can be checked to the exact row. |
| `services` | `bin/services.sh local up` | Draft: Postgres, Kafka and an Iceberg REST catalog. |
| `events` | 2081 events produced, namespace `app` | Draft: The app's events go to Kafka. The namespace is created before the first run. |
| `code` | `metrics.sql` | Draft: The metrics are two SQL materialized views: distinct users per account per day, and revenue from active subscriptions. |
| `run` | dry-run, then five flows COMPLETED | Draft: Dry-run checks the graph. The run snapshots Postgres, reads the new events, then refreshes the metrics. |
| `readback` | every table ok, total MRR | Draft: PyIceberg reads every table without Spark. All 164 daily active user rows and all 15 revenue rows match. |
| `down` | services stop | Draft: Stop the services. |

## What has to be readable

- The six jar names and `ok` in `jars`.
- `accounts=24 subscriptions=34 events=2081` in `data`.
- Each `Flow lake.app.<table> has COMPLETED.` and `Run is COMPLETED.` in `run`.
- Each `ok` line, `read-back passed` and `total MRR` in `readback`.

## Not filmed here

The Compose path (`bin/demo.sh`), which CI runs. Title cards and any pipeline diagram.
