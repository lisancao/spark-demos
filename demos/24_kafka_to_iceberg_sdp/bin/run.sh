#!/usr/bin/env bash
# Check the pipeline graph with dry-run, then run the pipeline once.
#
# The jars, the SQL extensions and the `lake` catalog go in a generated spark-defaults.conf
# (data/conf), not in spark-pipeline.yml and not as --jars/--conf flags:
#  - static settings in the spec can fail to apply at startup (SPARK-61825);
#  - in local mode spark-pipelines starts its Spark Connect server in a second JVM, which
#    does not get --jars (the Iceberg classes are then "not found"), but every JVM reads
#    SPARK_CONF_DIR/spark-defaults.conf.
# The S3 credentials are the demo's fixed MinIO credentials from bin/env.sh, not from this file.
# Run this once per fresh environment (bin/demo.sh does): SPARK-62332 is fixed for the upcoming
# Spark 4.4.0, which is not released yet, so every released version still has it, and a rerun
# can lose a flow's dependency and refresh tables in the wrong order.
set -euo pipefail
cd "$(dirname "$0")/.."
source .venv/bin/activate
source bin/env.sh
template="$(<spark-pipeline.template.yml)"
# Replace @DEMO@ with $PWD by prefix and suffix removal, not ${var//pat/rep}: a replacement
# string treats '&' as the match on bash 5.2 and keeps inner quotes on bash 4.2 and older
# (macOS /bin/bash 3.2). This form has no replacement string, so it works on every bash.
yaml=""; rest=$template
while [[ $rest == *@DEMO@* ]]; do yaml+="${rest%%@DEMO@*}$PWD"; rest=${rest#*@DEMO@}; done
printf '%s\n' "$yaml$rest" > spark-pipeline.yml
mkdir -p data/conf data/logs
cp conf/log4j2.properties data/conf/
cat > data/conf/spark-defaults.conf <<CONF
spark.ui.enabled                          false
spark.ui.showConsoleProgress              false
spark.jars                                $(ls "$PWD"/jars/*.jar | paste -sd, -)
spark.sql.extensions                      org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions
spark.sql.catalog.lake                    org.apache.iceberg.spark.SparkCatalog
spark.sql.catalog.lake.type               rest
spark.sql.catalog.lake.uri                $ICEBERG_REST_URI
spark.sql.catalog.lake.io-impl            org.apache.iceberg.aws.s3.S3FileIO
spark.sql.catalog.lake.s3.endpoint        $S3_ENDPOINT
spark.sql.catalog.lake.s3.path-style-access true
spark.sql.session.timeZone                UTC
CONF
export SPARK_LOCAL_IP="${SPARK_LOCAL_IP:-127.0.0.1}" SPARK_CONF_DIR="$PWD/data/conf"
for step in dry-run run; do
  echo "== spark-pipelines $step"
  spark-pipelines "$step" --spec spark-pipeline.yml > "data/logs/$step.log" 2>&1 || {
    grep -vE '^\s+at ' "data/logs/$step.log" | tail -n 40 >&2; exit 1; }
  grep -E '^[0-9-]+ [0-9:]+: (Flow .* has [A-Z]+\.|Run is [A-Z]+\.)' "data/logs/$step.log" |
    sed -E 's/^[0-9-]+ [0-9:]+: //' || true
done
