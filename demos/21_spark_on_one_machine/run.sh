#!/usr/bin/env bash
# Run one measurement on one Spark build.
#   ./run.sh <build> <java> <script> [args...]
# build: 3.5.10 | 4.0.5 | 4.1.4 | 4.2.1 | 4.3.0 (PyPI, in envs/spark-<v>) | master (a source build)
# java:  17 | 21
set -euo pipefail
cd "$(dirname "$0")"
build=$1 java=$2; shift 2
ENVS=${ENVS:-$HOME/spark-demos-wt/demo-19/demos/19_engines_on_one_box/envs}
MASTER=${MASTER:-$HOME/.local/opt/spark-master-8c456f4}
export JAVA_HOME=/usr/lib/jvm/java-$java-openjdk-amd64 PATH=/usr/lib/jvm/java-$java-openjdk-amd64/bin:$PATH
unset SPARK_HOME PYSPARK_SUBMIT_ARGS
if [ "$build" = master ]; then
  py=$ENVS/spark-4.3.0/bin/python
  export SPARK_HOME=$MASTER PYTHONPATH=$MASTER/python:$(ls $MASTER/python/lib/py4j-*-src.zip)
else
  py=$ENVS/spark-$build/bin/python
fi
export PYSPARK_PYTHON=$py PYSPARK_DRIVER_PYTHON=$py
exec "$py" "$@" 2> >(grep -v -E 'WARN|^\s*$|Setting default log level|To adjust logging level|NativeCodeLoader' >&2)
