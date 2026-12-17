"""Create the pipeline's namespace (lake.shop) before the first run.

On Spark 4.1.4, SDP does not create the spec's `database` in the catalog: without this step the
first dry-run stops with SCHEMA_NOT_FOUND for lake.shop. The demo makes it up front, through the
REST catalog, without starting Spark.
"""
import os

from pyiceberg.catalog import load_catalog

catalog = load_catalog("lake", type="rest", uri=os.environ.get("ICEBERG_REST_URI", "http://localhost:8181"))
catalog.create_namespace_if_not_exists("shop")
print("namespaces:", catalog.list_namespaces())
