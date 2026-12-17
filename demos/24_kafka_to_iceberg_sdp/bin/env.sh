# Sourced by the bin/ scripts. The S3 settings for this demo's local MinIO.
#
# They are fixed, not taken from the caller's shell: compose.yaml hard-codes the same
# credentials for MinIO and the REST catalog, and a shell set up for real AWS (a profile, a
# session token, an endpoint override) would otherwise send those to MinIO and fail.
# These credentials are for this local demo only. Never reuse them. To use another
# S3-compatible store, change them here, in compose.yaml and in bin/read_back.py.
unset AWS_PROFILE AWS_DEFAULT_PROFILE AWS_SESSION_TOKEN AWS_SECURITY_TOKEN AWS_ENDPOINT_URL \
  AWS_ENDPOINT_URL_S3 AWS_DEFAULT_REGION
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null
export AWS_ACCESS_KEY_ID=demo-admin AWS_SECRET_ACCESS_KEY=demo-password AWS_REGION=us-east-1
export S3_ENDPOINT="${S3_ENDPOINT:-http://localhost:9000}"
export ICEBERG_REST_URI="${ICEBERG_REST_URI:-http://localhost:8181}"
export KAFKA_BOOTSTRAP="${KAFKA_BOOTSTRAP:-localhost:29392}"
