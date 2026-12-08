#!/usr/bin/env bash
# Start a local Spark Connect server for one build, in the foreground.  connect_server.sh <build> <java> <port>
set -euo pipefail
build=$1 java=$2 port=$3
ENVS=${ENVS:-$HOME/spark-demos-wt/demo-19/demos/19_engines_on_one_box/envs}
export JAVA_HOME=/usr/lib/jvm/java-$java-openjdk-amd64
if [ "$build" = master ]; then export SPARK_HOME=${MASTER:-$HOME/.local/opt/spark-master-8c456f4}
else export SPARK_HOME=$ENVS/spark-$build/lib/python3.11/site-packages/pyspark; fi
exec "$SPARK_HOME/bin/spark-submit" --class org.apache.spark.sql.connect.service.SparkConnectServer \
  --master 'local[*]' --conf spark.ui.enabled=false --conf spark.connect.grpc.binding.port=$port spark-internal
