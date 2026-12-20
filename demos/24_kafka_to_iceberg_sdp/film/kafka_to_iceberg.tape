# Demo 24 run end to end, one beat per README step. Storyboard: storyboard.md.
#   film render demos/24_kafka_to_iceberg_sdp/film/kafka_to_iceberg.tape --format chapter
# Each beat is its own VHS session; the services and data/ carry over between beats.
Set TypingSpeed 35ms
Set WaitPattern /❯$/
Set WaitTimeout 900s
Set FontFamily "JetBrains Mono"

# Setup, off camera at the start of every clip. The same exports as the README's line before
# step 1, which beat 1 also types on camera.
Hide
Type "cd $FILM_DEMO && export VIRTUAL_ENV_DISABLE_PROMPT=1 SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf && setopt interactivecomments" Enter
Type "[[ -n $FILM_REAL ]] || PROMPT='%F{magenta}❯%f '; clear" Enter
Sleep 1s
Show

# beat: setup | 1. Python environment
Type "# Once per shell: Spark on localhost, with the demo's log settings" Enter
Type "export SPARK_LOCAL_IP=127.0.0.1 SPARK_CONF_DIR=$PWD/conf" Enter
Type "# 1. A venv with PySpark (pipelines extra), PyIceberg and DuckDB" Enter
Type "bin/setup.sh" Enter
Wait
Sleep 4s

# beat: jars | 2. Jars
Type "# 2. Iceberg runtime, its AWS bundle and the Kafka connector, SHA-1 checked" Enter
Type "bin/fetch_jars.sh" Enter
Wait
Sleep 5s

# beat: data | 3. Orders and expected results
Type "# 3. Seeded orders, with test orders and replays, and the expected gold table" Enter
Type ".venv/bin/python bin/generate.py" Enter
Wait
Sleep 5s

# beat: services | 4. Kafka, MinIO, Iceberg REST catalog
Type "# 4. Kafka, MinIO and an Iceberg REST catalog (no Docker here)" Enter
Type "bin/services.sh local up" Enter
Wait
Sleep 4s

# beat: orders | 5. Orders into Kafka
Type "# 5. The orders into the Kafka topic orders, and the namespace lake.shop" Enter
Type ".venv/bin/python bin/produce_orders.py" Enter
Wait
Type ".venv/bin/python bin/create_namespace.py" Enter
Wait
Sleep 4s

# beat: bronze | 6. Bronze: a streaming table on Kafka
Type "# 6. Bronze is a streaming table: every Kafka message, raw" Enter
Type "sed -n '/^@dp.table/,$p' transformations/bronze_orders.py" Enter
Wait
Sleep 8s

# beat: silvergold | 7. Silver and gold: SQL materialized views
Type "# 7. Silver parses and dedupes; gold is revenue per day" Enter
Type "grep -hv '^--' transformations/silver_orders.sql transformations/gold_daily_revenue.sql" Enter
Wait
Sleep 10s

# beat: run | 8. dry-run, then run
Type "# 8. Check the graph with dry-run, then run the pipeline once" Enter
Type "bin/run.sh" Enter
Wait
Sleep 6s

# beat: readback | 9. Read back with PyIceberg and DuckDB
Type "# 9. Read the Iceberg tables without Spark and check them" Enter
Type ".venv/bin/python bin/read_back.py" Enter
Wait
Sleep 8s

# beat: down | 10. Stop the services
Type "bin/services.sh local down" Enter
Wait
Sleep 2s
