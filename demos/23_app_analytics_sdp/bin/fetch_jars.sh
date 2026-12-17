#!/usr/bin/env bash
# Download the released jars Spark needs into jars/ and check each against the SHA-1 that the
# repository publishes next to it. Set MAVEN_REPO to use a mirror (default: Maven Central).
# Retries cover HTTP 429 and 5xx: Maven Central rate-limits busy shared IPs such as CI runners.
set -euo pipefail
cd "$(dirname "$0")/.."
source versions.env
REPO="${MAVEN_REPO:-https://repo1.maven.org/maven2}"
fetch() { curl -fsSL --retry 6 --retry-max-time 300 "$@"; }
# The Kafka connector's own dependencies, from spark-sql-kafka's pom for each Spark release.
case "$SPARK_VERSION" in
  4.3.*) KAFKA_CLIENTS=3.9.2; POOL2=2.13.1 ;;
  4.1.*) KAFKA_CLIENTS=3.9.1; POOL2=2.12.1 ;;
  *) echo "no Kafka connector versions recorded for Spark $SPARK_VERSION" >&2; exit 2 ;;
esac
# Download into a temp dir and move it to jars/ only after every check passes, so a failed or
# partial download never leaves jars that bin/demo.sh would use.
rm -rf jars jars.tmp && mkdir -p jars.tmp
trap 'rm -rf jars.tmp' EXIT
for coord in \
  "org/apache/iceberg/$ICEBERG_SPARK_RUNTIME/$ICEBERG_VERSION" \
  "org/apache/spark/spark-sql-kafka-0-10_2.13/$SPARK_VERSION" \
  "org/apache/spark/spark-token-provider-kafka-0-10_2.13/$SPARK_VERSION" \
  "org/apache/kafka/kafka-clients/$KAFKA_CLIENTS" \
  "org/apache/commons/commons-pool2/$POOL2" \
  "org/postgresql/postgresql/$POSTGRES_JDBC_VERSION"; do
  version="${coord##*/}"; artifact="$(basename "$(dirname "$coord")")"; jar="$artifact-$version.jar"
  fetch -o "jars.tmp/$jar" "$REPO/$coord/$jar"
  want="$(fetch "$REPO/$coord/$jar.sha1" | cut -c1-40)"
  have="$(sha1sum "jars.tmp/$jar" | cut -c1-40)"
  [[ "$want" == "$have" ]] || { echo "checksum mismatch for $jar (want $want, have $have)" >&2; exit 1; }
  printf '%-46s %s ok\n' "$jar" "$have"
done
mv jars.tmp jars
