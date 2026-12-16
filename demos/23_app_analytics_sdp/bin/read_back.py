"""Read the pipeline's Iceberg tables with PyIceberg (no Spark) and check them.

Every table's row count, and every value in the two metric tables, must equal what
bin/generate.py computed in plain Python from the same source data. Exits 1 on any
difference. Writes what it read to data/read_back.json.
"""
import json
import os
import sys
from pathlib import Path

from pyiceberg.catalog import load_catalog

DATA = Path(__file__).resolve().parent.parent / "data"
expected = json.loads((DATA / "expected.json").read_text())
catalog = load_catalog("lake", type="rest", uri=os.environ.get("ICEBERG_REST_URI", "http://localhost:8181"))


def rows(table):
    return catalog.load_table(f"app.{table}").scan().to_arrow().to_pylist()


got, failures = {}, []
for table in ["bronze_accounts", "bronze_subscriptions", "bronze_events", "daily_active_users", "revenue_by_account"]:
    data = rows(table)
    got[table] = {"rows": len(data)}
    if table == "daily_active_users":
        got[table]["values"] = sorted([r["account_id"], r["day"].isoformat(), r["active_users"]] for r in data)
    if table == "revenue_by_account":
        got[table]["values"] = sorted([r["account_id"], r["account_name"], r["plan"], str(r["mrr"]),
                                       r["active_subscriptions"]] for r in data)
    for key, want in expected[table].items():
        ok = got[table][key] == want
        if not ok:
            failures.append(f"{table}.{key}")
        if key == "rows":
            print(f"{'ok  ' if ok else 'FAIL'} {table:22s} rows={got[table]['rows']} (expected {want})")
        else:
            print(f"{'ok  ' if ok else 'FAIL'} {table:22s} all {len(want)} rows match the Python recompute"
                  if ok else f"FAIL {table:22s} values differ from the Python recompute")

top = sorted(got["revenue_by_account"]["values"], key=lambda r: -float(r[3]))[:3]
print("top MRR:", "; ".join(f"{r[1]} ({r[2]}) {r[3]}" for r in top))
total_mrr = sum(float(r[3]) for r in got["revenue_by_account"]["values"])
print(f"total MRR: {total_mrr:.2f}")
(DATA / "read_back.json").write_text(json.dumps(got, indent=1) + "\n")
if failures:
    print("read-back failed:", ", ".join(failures))
    sys.exit(1)
print("read-back passed")
