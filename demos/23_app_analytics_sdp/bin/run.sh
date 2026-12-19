#!/usr/bin/env bash
# Check the pipeline graph with dry-run, then run the pipeline once.
#
# The jars, the SQL extensions and the `lake` catalog go in a generated spark-defaults.conf
# (data/conf), not in spark-pipeline.yml and not as --jars/--conf flags:
#  - static settings in the spec can fail to apply at startup (SPARK-61825);
#  - in local mode spark-pipelines starts its Spark Connect server in a second JVM, which
#    does not get --jars (the Iceberg classes are then "not found"), but every JVM reads
#    SPARK_CONF_DIR/spark-defaults.conf.
# Run this once per fresh environment (bin/demo.sh does): a rerun can refresh tables in the
# wrong order (SPARK-62332, also filed as SPARK-60555). It is fixed for the upcoming Spark
# 4.4.0, which is not released yet, so every released version still has it.
set -euo pipefail
cd "$(dirname "$0")/.."
source .venv/bin/activate
# A plain string replace, so no character in the path has a special meaning here.
python -c 'import sys; t = open(sys.argv[1]).read(); open(sys.argv[2], "w").write(t.replace("@DEMO@", sys.argv[3]))' \
  spark-pipeline.template.yml spark-pipeline.yml "$PWD"
mkdir -p data/conf data/logs
cp conf/log4j2.properties data/conf/
cat > data/conf/spark-defaults.conf <<CONF
spark.ui.enabled                false
spark.ui.showConsoleProgress    false
spark.jars                      $(ls "$PWD"/jars/*.jar | paste -sd,)
spark.sql.extensions            org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions
spark.sql.catalog.lake          org.apache.iceberg.spark.SparkCatalog
spark.sql.catalog.lake.type     rest
spark.sql.catalog.lake.uri      ${ICEBERG_REST_URI:-http://localhost:8181}
spark.sql.session.timeZone      UTC
CONF
export SPARK_LOCAL_IP="${SPARK_LOCAL_IP:-127.0.0.1}" SPARK_CONF_DIR="$PWD/data/conf"
for step in dry-run run; do
  echo "== spark-pipelines $step"
  spark-pipelines "$step" --spec spark-pipeline.yml > "data/logs/$step.log" 2>&1 || {
    grep -vE '^\s+at ' "data/logs/$step.log" | tail -n 40 >&2; exit 1; }
  grep -E '^[0-9-]+ [0-9:]+: (Flow .* has [A-Z]+\.|Run is [A-Z]+\.)' "data/logs/$step.log" |
    sed -E 's/^[0-9-]+ [0-9:]+: //' || true
done
