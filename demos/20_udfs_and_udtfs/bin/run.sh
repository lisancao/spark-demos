#!/usr/bin/env bash
# Run one example by its file, whatever the language:
#   bin/run.sh 01_scalar_udfs.py | scala/KitchenScala.scala | java/kitchen/KitchenJava.java | sql/udfs.sql
set -euo pipefail
cd "$(dirname "$0")/.."
export SPARK_CONF_DIR="$PWD/conf" SPARK_LOCAL_IP="${SPARK_LOCAL_IP:-127.0.0.1}"
SPARK_HOME="${SPARK_HOME:-$HOME/.local/opt/spark}"
case "$1" in
  *.py)    exec .venv/bin/python "$1" ;;
  *.scala) exec "$SPARK_HOME/bin/spark-submit" --class kitchen.KitchenScala jars/kitchen-udfs.jar ;;
  *.java)  exec "$SPARK_HOME/bin/spark-submit" --class kitchen.KitchenJava jars/kitchen-udfs.jar ;;
  *.sql)   exec "$SPARK_HOME/bin/spark-sql" -i sql/orders.sql -f "$1" ;;
  *) echo "don't know how to run $1" >&2; exit 2 ;;
esac
