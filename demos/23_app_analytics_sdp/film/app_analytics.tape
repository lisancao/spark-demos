# Demo 23 run end to end, one beat per README step. Storyboard: storyboard.md.
#   film render demos/23_app_analytics_sdp/film/app_analytics.tape --format chapter
# Each beat is its own VHS session; the services and data/ carry over between beats.
Set TypingSpeed 35ms
Set WaitPattern /❯$/
Set WaitTimeout 900s
Set FontFamily "JetBrains Mono"

# Setup, off camera at the start of every clip. The same exports as the README's step 3.
Hide
Type "cd $FILM_DEMO && export VIRTUAL_ENV_DISABLE_PROMPT=1 SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf && setopt interactivecomments" Enter
Type "[[ -n $FILM_REAL ]] || PROMPT='%F{magenta}❯%f '; clear" Enter
Sleep 1s
Show

# beat: setup | 1. Python environment
Type "# 1. A venv with PySpark (pipelines extra) and PyIceberg" Enter
Type "bin/setup.sh" Enter
Wait
Sleep 4s

# beat: jars | 2. Jars
Type "# 2. Iceberg, Kafka connector and Postgres JDBC jars, SHA-1 checked" Enter
Type "bin/fetch_jars.sh" Enter
Wait
Sleep 5s

# beat: data | 3. App data and expected metrics
Type "# 3. Seeded app tables and events, plus the metrics computed in plain Python" Enter
Type "export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf" Enter
Type ".venv/bin/python bin/generate.py" Enter
Wait
Sleep 4s

# beat: services | 4. Postgres, Kafka, Iceberg REST catalog
Type "# 4. Postgres, Kafka and an Iceberg REST catalog (no Docker here)" Enter
Type "bin/services.sh local up" Enter
Wait
Sleep 4s

# beat: events | 5. App events into Kafka
Type "# 5. The app's events into the Kafka topic app_events" Enter
Type ".venv/bin/python bin/produce_events.py 2>/dev/null" Enter
Wait
Type ".venv/bin/python bin/create_namespace.py" Enter
Wait
Sleep 4s

# beat: code | 6. The metric tables
Type "# 6. The metrics are SQL materialized views over the bronze tables" Enter
Type "grep -v '^--' transformations/metrics.sql" Enter
Wait
Sleep 8s

# beat: run | 7. dry-run, then run
Type "# 7. Check the graph with dry-run, then run the pipeline once" Enter
Type "bin/run.sh" Enter
Wait
Sleep 6s

# beat: readback | 8. Read back with PyIceberg
Type "# 8. Read every Iceberg table without Spark and check it" Enter
Type ".venv/bin/python bin/read_back.py" Enter
Wait
Sleep 8s

# beat: down | 9. Stop the services
Type "bin/services.sh local down" Enter
Wait
Sleep 2s
