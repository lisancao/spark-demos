#!/usr/bin/env bash
# Build the JVM examples (Java and Scala) into jars/kitchen-udfs.jar against the Spark 4.3.0 tarball.
# Uses the Scala compiler that ships in Spark's own jars/, so there's nothing else to install.
set -euo pipefail
cd "$(dirname "$0")/.."
SPARK_HOME="${SPARK_HOME:-$HOME/.local/opt/spark}"   # a Spark 4.3.0 tarball
rm -rf build && mkdir -p build jars
CP="$SPARK_HOME/jars/*"
java -cp "$CP" scala.tools.nsc.Main -nowarn -usejavacp -d build scala/*.scala java/kitchen/*.java
javac -nowarn -cp "$CP:build" -d build java/kitchen/*.java 2>&1 | grep -v '^Note:' || true
jar cf jars/kitchen-udfs.jar -C build .
echo "built jars/kitchen-udfs.jar"
