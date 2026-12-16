"""Create the pipeline's namespace (lake.shop) before the first run.

A first run can fail when the catalog has no current namespace (SPARK-62202), so the demo
makes it up front, through the REST catalog, without starting Spark.
"""
import os

from pyiceberg.catalog import load_catalog

catalog = load_catalog("lake", type="rest", uri=os.environ.get("ICEBERG_REST_URI", "http://localhost:8181"))
catalog.create_namespace_if_not_exists("shop")
print("namespaces:", catalog.list_namespaces())
