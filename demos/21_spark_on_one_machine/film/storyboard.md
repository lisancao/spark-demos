# Film: Spark on one machine, before and after Project Feather

Every beat runs the demo for real: `tour.py` through `run.sh` on PyPI Spark 4.3.0 (Java 17) or the
master build (Java 21), and `hello.py` against a reused local Connect server. VO lines are drafts
written from the post and checked against runs on 2026-12-08; holds are sized at 150 words a minute.
Captions name what runs and never quote a take's numbers.

```bash
film render demos/21_spark_on_one_machine/film/local.tape                    # landscape
film render demos/21_spark_on_one_machine/film/local.tape --format square
```

Needs: `envs/` per README (or `ENVS` pointing at demo 19's), the master build at
`~/.local/opt/spark-master-8c456f4` for `pipelined`, and no local Connect server running before `reuse`.

## Beats

| beat | shows | VO | zoom |
|---|---|---|---|
| `plan` | `tour.py` open on `def plan`, `:Run plan` on 4.3: three exchanges and the time with single-task execution off, none and the time with it on | A thousand rows, a distinct, a group by and an order by. With single task execution off, Spark plans three shuffles. Turn it on and the whole query is one task, and it's about twice as fast. | |
| `suite` | `tour.py` on `def suite`, `:Run suite`: fixtures from a list and from pandas, flag off and on | Now a test suite's worth of tiny DataFrames. Built from a list, the flag does nothing, because that plan isn't something the rule recognises. Built from pandas, it goes through Arrow, and with the flag on the suite gets a lot faster. | |
| `pipelined` | `:Run pipelined` on master: both exchanges marked isPipelined | On master there's the next piece of Feather, local repartition. Both shuffles in this plan are pipelined, so the stages hand rows to each other in memory instead of writing files. It's internal and experimental for now. | |
| `reuse` | `export SPARK_LOCAL_CONNECT_REUSE=1`, then `hello.py` three times: the first starts a local Connect server, the next two reconnect | And the part Feather doesn't touch, starting Spark. With this one environment variable, the first run starts a local Spark Connect server, and every new Python process after that just reconnects, so it gets its answer in about half a second. | |

## What has to be readable

The exchange counts, both times in `plan`, all four suite lines, both `isPipelined=true` lines, and
each `hello.py` line with its seconds.
