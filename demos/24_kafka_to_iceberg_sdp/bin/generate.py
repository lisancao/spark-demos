"""Make the order events and the results the pipeline must produce from them.

Writes data/orders.jsonl (one Kafka message per line, in send order) and data/expected.json.
The seed is fixed, so every run makes the same data. The expected values are computed here in
plain Python, independently of Spark, and bin/read_back.py checks the Iceberg tables against them.

The data has the two things silver has to handle: test orders (status "test") and orders the
producer sent twice (at-least-once delivery replays a message).
"""
import json
import random
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"
SEED, ORDERS, DAYS = 24, 1200, 7

# A run starts here, so data/ must not hold an earlier one: its streaming checkpoint has already
# read Kafka offsets 0 to 1247, so bronze would skip every message of the new topic.
if (DATA / "pipeline-storage").exists():
    raise SystemExit("data/ holds an earlier run. Stop the services (bin/services.sh compose down "
                     "or bin/services.sh local down), delete data/, then run this again.")
START = datetime(2026, 12, 1, tzinfo=timezone.utc)

rng = random.Random(SEED)
orders = []
for i in range(ORDERS):
    ordered_at = START + timedelta(seconds=rng.randrange(DAYS * 86400))
    orders.append({
        "order_id": f"o-{i:05d}",
        "customer_id": f"c-{rng.randrange(150):03d}",
        "amount": rng.randrange(500, 25000) / 100,
        "status": rng.choices(["placed", "cancelled", "test"], weights=[85, 10, 5])[0],
        "ordered_at": ordered_at.strftime("%Y-%m-%dT%H:%M:%SZ"),
    })
orders.sort(key=lambda o: o["ordered_at"])

# Replay about 4% of the messages later in the stream, the way a retrying producer does.
messages = list(orders)
for o in rng.sample(orders, k=ORDERS // 25):
    messages.insert(rng.randrange(messages.index(o) + 1, len(messages) + 1), o)

silver = {o["order_id"]: o for o in orders if o["status"] != "test"}
gold = defaultdict(lambda: [0, Decimal("0")])
for o in silver.values():
    if o["status"] == "placed":
        day = gold[o["ordered_at"][:10]]
        day[0] += 1
        day[1] += Decimal(str(o["amount"]))

expected = {
    "bronze_orders": {"rows": len(messages)},
    "silver_orders": {"rows": len(silver)},
    "gold_daily_revenue": {"rows": len(gold),
                           "values": sorted([d, n, f"{r:.2f}"] for d, (n, r) in gold.items())},
}
DATA.mkdir(parents=True, exist_ok=True)
(DATA / "orders.jsonl").write_text("".join(json.dumps(m) + "\n" for m in messages))
(DATA / "expected.json").write_text(json.dumps(expected, indent=1) + "\n")
tests = sum(o["status"] == "test" for o in orders)
print(f"messages={len(messages)} orders={ORDERS} replayed={len(messages) - ORDERS} test={tests} "
      f"silver_rows={len(silver)} gold_days={len(gold)}")
