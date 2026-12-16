#!/usr/bin/env bash
# Download the released jars Spark needs into jars/ and check each against the SHA-1 that the
# repository publishes next to it. Set MAVEN_REPO to use a mirror (default: Maven Central).
set -euo pipefail
cd "$(dirname "$0")/.."
source versions.env
REPO="${MAVEN_REPO:-https://repo1.maven.org/maven2}"
# Maven Central rate-limits busy shared IPs (HTTP 429), so retry with backoff.
fetch() { curl -fsSL --retry 6 --retry-delay 10 --retry-all-errors "$@"; }
# The Kafka connector's own dependencies, from spark-sql-kafka's pom for each Spark release.
case "$SPARK_VERSION" in
  4.3.*) KAFKA_CLIENTS=3.9.2; POOL2=2.13.1 ;;
  4.1.*) KAFKA_CLIENTS=3.9.1; POOL2=2.12.1 ;;
  *) echo "no Kafka connector versions recorded for Spark $SPARK_VERSION" >&2; exit 2 ;;
esac
rm -rf jars && mkdir -p jars
# iceberg-aws-bundle is the AWS SDK that Iceberg's S3FileIO needs to write to MinIO.
for coord in \
  "org/apache/iceberg/$ICEBERG_SPARK_RUNTIME/$ICEBERG_VERSION" \
  "org/apache/iceberg/iceberg-aws-bundle/$ICEBERG_VERSION" \
  "org/apache/spark/spark-sql-kafka-0-10_2.13/$SPARK_VERSION" \
  "org/apache/spark/spark-token-provider-kafka-0-10_2.13/$SPARK_VERSION" \
  "org/apache/kafka/kafka-clients/$KAFKA_CLIENTS" \
  "org/apache/commons/commons-pool2/$POOL2"; do
  version="${coord##*/}"; artifact="$(basename "$(dirname "$coord")")"; jar="$artifact-$version.jar"
  fetch -o "jars/$jar" "$REPO/$coord/$jar"
  want="$(fetch "$REPO/$coord/$jar.sha1" | cut -c1-40)"
  have="$(sha1sum "jars/$jar" | cut -c1-40)"
  [[ "$want" == "$have" ]] || { echo "checksum mismatch for $jar (want $want, have $have)" >&2; exit 1; }
  printf '%-46s %s ok\n' "$jar" "$have"
done
