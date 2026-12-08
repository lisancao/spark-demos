# Notes: every number the post quotes

Post: "Spark on One Machine, Before and After Project Feather". Run on 8 December 2026.

Machine: AMD Ryzen 7 7800X3D (16 threads), 156 GB RAM, NVMe, Linux 7.0. Python 3.11.15, pandas 2.2.3.
OpenJDK 17.0.21.1 for 3.5.10 to 4.3.0 (PyPI), OpenJDK 21.0.13.1 for 4.3.0 again and for master
(source build `8c456f487d9`, 2026-12-04, reported as 5.0.0.dev0). Other containers were up and idle
(Home Assistant, Airflow, a wiki, Unity Catalog); load average 2 to 4 during the runs. All runs
`local[*]`, Spark UI off, each version's defaults unless a row names a setting.

`python3 summarize.py` rebuilds `results/summary.json` and prints every table below.

## Fresh classic process (`cold.py`, `results/cold-j*.jsonl`): median of 5 launches, interleaved

| Build | Session (`getOrCreate`) | First query | import + session + first query |
|---|---|---|---|
| 3.5.10 | 1,306 ms | 1,946 ms | 3,430 ms |
| 4.0.5 | 2,335 | 1,851 | |
| 4.1.4 | 2,377 | 1,793 | |
| 4.2.1 | 2,538 | 1,845 | |
| 4.3.0, single-task off | 2,592 | 1,932 | 4,608 |
| 4.3.0, single-task on | 2,628 | 1,619 | 4,312 |
| 4.3.0 Java 21, off / on | 2,631 / 2,588 | 1,847 / 1,573 | |
| master, off / on | 2,477 / 2,454 | 1,972 / 1,741 | |

First query = "group by, order by" over `data/orders_1k.parquet` (1,000 rows, written with pyarrow so
no Spark job warms the JVM first). The session-start jump in 4.0 is SPARK-49086 (spark-mllib session
extension), measured in demo 19 NOTES ("Session start").

## Small queries (`warm.py`, `results/warm-j*.jsonl`): median of 40 runs, each DataFrame rebuilt

Sum over five shapes: 3.5.10 355.7 ms; 4.0.5 419.3; 4.1.4 419.2; 4.2.1 438.2; 4.3.0 off 430.5, on
264.6; 4.3.0 Java 21 off 434.9, on 272.7; master off 411.5, on 267.6. Per query (3.5.10 / 4.3.0 off /
4.3.0 on): group by 58.4 / 70.6 / 56.5; group by, order by 64.7 / 83.5 / 54.2; rank per store 76.1 /
88.9 / 54.0; distinct, group, order 75.7 / 92.2 / 50.2; rollup 80.8 / 95.3 / 49.7. Exchanges with
the flag on: 0 for all five. Off and on alternate rep by rep in one session.

## Test suite (`suite.py`, `results/suite-j*.jsonl`): 200 cases after 10 warm-up cases

pandas fixtures: 3.5.10 34.9 s; 4.0.5 42.8; 4.1.4 44.6; 4.2.1 13.3; 4.3.0 off 13.2, on 6.4;
4.3.0 Java 21 off 15.2, on 6.9; master off 12.8, on 6.7. List fixtures: 3.5.10 34.3; 4.0.5 45.6;
4.1.4 44.2; 4.2.1 25.3; 4.3.0 25.3 / 25.2; master 16.7 / 16.5 (the master drop is not traced to a
change). `spark.sql.execution.arrow.pyspark.enabled` reads false through 4.1.4 and true from 4.2.1.

## pandas round trip (`pandas_io.py`, `results/pandas-j*.jsonl`): 200,000 rows, median of 5

Defaults: 3.5.10 2,421 ms; 4.0.5 2,436; 4.1.4 2,527; 4.2.1 313; 4.3.0 292 (Java 17), 207 (Java 21);
master 211. Arrow forced on: 3.5.10 517; 4.0.5 291; 4.1.4 293.

## Spark set up for one machine (`profile.sh`, `results/profile-*.jsonl`)

`LOCAL_PROFILE=1`: single-task execution on, `spark.sql.shuffle.partitions=16`,
`spark.sql.codegen.cache.maxEntries=1000`. Five small queries: 4.3.0 367.1 ms with the flag off
(partitions and cache only), 252.5 on; master 324.9 / 238.1. Suite (pandas, on): 4.3.0 6.1 s,
master 6.0 s. First query: 4.3.0 1,621 ms, master 1,813.

## Spark Connect

- Server already running (`connect_cold.py`, `results/connect-j*.jsonl`), fresh client process,
  import to collected rows, median of 5 after one warm-up client: 4.0.5 531 ms, 4.1.4 511, 4.2.1 513,
  4.3.0 499, master 502. The 4.0.5 to 4.2.1 envs needed grpcio installed first (`connect_rest.sh`).
- Reused local server, SPARK-57787 (`reuse.sh`, `results/reuse-j*.jsonl`): 4.3.0 first launch
  5,653 ms, next ten median 542 ms (491 to 598); master 7,681 ms, then 494.5 ms (456 to 560).

## Arrow cache (`cache.py`, `results/cache.jsonl`): 2M rows, compression off (the default)

4.3.0 default / Arrow: build 1,522 / 1,287 ms; size 34.6 / 69.4 MB; aggregation 95.3 / 92.4 ms;
`toArrow()` 146.8 / 145.6 ms. Master: 1,611 / 1,307; 34.6 / 69.4; 81.2 / 79.1; 131.7 / 139.8.

## Local repartition, master only (`pipelined.py`, `results/pipelined.jsonl`): median of 9

`spark.range(0, n, 1, 4)` grouped by 1,000 keys, 4 shuffle partitions, Java 21. Off / on (2 exchanges
marked `isPipelined=true` when on): 1M 70.6 / 61.9 ms; 10M 90.8 / 80.4; 100M 308.9 / 309.1. 4.3.0
off for reference: 77.1, 91.5, 324.4. An `orderBy` on top kept the plan regular (range partitioning
samples its input in a separate job), so the query has none.

## Worked examples (`examples/`, single runs, 2026-12-08)

`examples/test_orders.py` (50 pytest cases, `pytest -q` wall time incl. session start, two runs each):
4.3.0 single-task on 6.13 / 6.16 s, off 8.10 / 8.12 s; 3.5.10 defaults 13.15 / 13.23 s.
`examples/pandas_round_trip.py` (200,000 rows): 4.3.0 1.59 s cold, 0.44 s second run; 3.5.10 2.93 / 1.71 s.
`hello.py` with `SPARK_LOCAL_CONNECT_REUSE=1` on 4.3.0, filmed: 5.72, 0.55, 0.54 s.
`examples/explain_plan.py`: 3 exchanges / 9 operators off, 0 / 4 on.

## Not measured

Joins, Python UDFs, large scans (see demo 19), clusters, Spark Connect with single-task execution on.
