"""Read the pipeline's Iceberg tables without Spark, with PyIceberg and DuckDB, and check them.

Every table's row count, and every row of gold_daily_revenue, must equal what bin/generate.py
computed in plain Python. Exits 1 on any difference. Writes what it read to data/read_back.json.
"""
import json
import os
import sys
from pathlib import Path

from pyiceberg.catalog import load_catalog

DATA = Path(__file__).resolve().parent.parent / "data"
expected = json.loads((DATA / "expected.json").read_text())
catalog = load_catalog(
    "lake",
    type="rest",
    uri=os.environ.get("ICEBERG_REST_URI", "http://localhost:8181"),
    **{
        "s3.endpoint": os.environ.get("S3_ENDPOINT", "http://localhost:9000"),
        # The demo's fixed MinIO credentials, the same as in bin/env.sh and compose.yaml. They are not
        # read from the environment: README step 9 runs this without bin/env.sh, and a shell set up
        # for real AWS would send its own keys to MinIO.
        "s3.access-key-id": "demo-admin",
        "s3.secret-access-key": "demo-password",
        "s3.region": "us-east-1",
    },
)

got, failures = {}, []
for name in ["bronze_orders", "silver_orders", "gold_daily_revenue"]:
    table = catalog.load_table(f"shop.{name}")
    data = table.scan().to_arrow().to_pylist()
    got[name] = {"rows": len(data), "location": table.metadata.location}
    if name == "gold_daily_revenue":
        got[name]["values"] = sorted([r["day"].isoformat(), r["orders"], f"{r['revenue']:.2f}"] for r in data)
    for key, want in expected[name].items():
        ok = got[name][key] == want
        failures += [] if ok else [f"{name}.{key}"]
        if key == "rows":
            print(f"{'ok  ' if ok else 'FAIL'} {name:19s} rows={got[name]['rows']} (expected {want})")
        else:
            print(f"{'ok  ' if ok else 'FAIL'} {name:19s} " +
                  (f"all {len(want)} days match the Python recompute" if ok else "values differ from the Python recompute"))
print("gold_daily_revenue is at", got["gold_daily_revenue"]["location"])

# A second engine on the same table: DuckDB queries the Arrow data PyIceberg scanned.
duck = catalog.load_table("shop.gold_daily_revenue").scan().to_duckdb(table_name="gold_daily_revenue")
top = duck.sql("SELECT day, orders, revenue FROM gold_daily_revenue ORDER BY revenue DESC LIMIT 3").fetchall()
print("DuckDB, top days by revenue:", "; ".join(f"{d} {n} orders {r}" for d, n, r in top))
total = duck.sql("SELECT SUM(revenue) FROM gold_daily_revenue").fetchall()[0][0]
want_total = sum(float(v[2]) for v in expected["gold_daily_revenue"]["values"])
ok = abs(float(total) - want_total) < 0.005
failures += [] if ok else ["duckdb.total"]
print(f"{'ok  ' if ok else 'FAIL'} DuckDB total revenue {total} (expected {want_total:.2f})")

(DATA / "read_back.json").write_text(json.dumps(got, indent=1) + "\n")
if failures:
    print("read-back failed:", ", ".join(failures))
    sys.exit(1)
print("read-back passed")
