#!/usr/bin/env bash
# Download the released jars Spark needs into jars/ and check each against the SHA-1 that the
# repository publishes next to it. Set MAVEN_REPO to use a mirror (default: Maven Central).
set -euo pipefail
cd "$(dirname "$0")/.."
source versions.env
REPO="${MAVEN_REPO:-https://repo1.maven.org/maven2}"
# Maven Central rate-limits busy shared IPs (HTTP 429), so retry with backoff.
fetch() { curl -fsSL --retry 6 --retry-delay 10 --retry-all-errors "$@"; }
# sha1sum on Linux, shasum on macOS.
sha1() { if command -v sha1sum >/dev/null; then sha1sum "$1"; else shasum -a 1 "$1"; fi | cut -c1-40; }
# The Kafka connector's own dependencies, from spark-sql-kafka's pom for each Spark release.
case "$SPARK_VERSION" in
  4.3.*) KAFKA_CLIENTS=3.9.2; POOL2=2.13.1 ;;
  4.1.*) KAFKA_CLIENTS=3.9.1; POOL2=2.12.1 ;;
  *) echo "no Kafka connector versions recorded for Spark $SPARK_VERSION" >&2; exit 2 ;;
esac
# Download into a staging folder and replace jars/ only when every jar has passed its check,
# so an interrupted or failed download never leaves a jars/ that looks complete.
staging="$(mktemp -d jars.partial.XXXXXX)"
trap 'rm -rf "$staging"' EXIT
# iceberg-aws-bundle is the AWS SDK that Iceberg's S3FileIO needs to write to MinIO.
for coord in \
  "org/apache/iceberg/$ICEBERG_SPARK_RUNTIME/$ICEBERG_VERSION" \
  "org/apache/iceberg/iceberg-aws-bundle/$ICEBERG_VERSION" \
  "org/apache/spark/spark-sql-kafka-0-10_2.13/$SPARK_VERSION" \
  "org/apache/spark/spark-token-provider-kafka-0-10_2.13/$SPARK_VERSION" \
  "org/apache/kafka/kafka-clients/$KAFKA_CLIENTS" \
  "org/apache/commons/commons-pool2/$POOL2"; do
  version="${coord##*/}"; artifact="$(basename "$(dirname "$coord")")"; jar="$artifact-$version.jar"
  fetch -o "$staging/$jar" "$REPO/$coord/$jar"
  want="$(fetch "$REPO/$coord/$jar.sha1" | cut -c1-40)"
  have="$(sha1 "$staging/$jar")"
  [[ "$want" == "$have" ]] || { echo "checksum mismatch for $jar (want $want, have $have)" >&2; exit 1; }
  printf '%-46s %s ok\n' "$jar" "$have"
done
touch "$staging/.complete"
rm -rf jars && mv "$staging" jars
