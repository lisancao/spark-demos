"""Collapse results/*.jsonl into the numbers the post quotes: results/summary.json + a printed table.

  python3 summarize.py            (plain Python, no Spark needed)
"""
import collections, glob, json, os, statistics as st

HERE = os.path.dirname(os.path.abspath(__file__))
R = os.path.join(HERE, "results")


def load(pattern):
    rows = []
    for p in sorted(glob.glob(os.path.join(R, pattern))):
        rows += [json.loads(l) for l in open(p) if l.strip()]
    return rows


def label(r):
    v = "master" if r["spark"].startswith("5.0.0") else r["spark"]
    v = f"{v} (Java {r['java'].split('.')[0]})" if "java" in r else v
    return v + (" local-profile" if r.get("local_profile") else "")


def summary():
    out = collections.OrderedDict()
    # cold: median over launches of session and first-query time
    cold = collections.defaultdict(list)
    for r in load("*cold-j*.jsonl"):
        cold[(label(r), r["feather"])].append(r)
    out["cold"] = {f"{k[0]} feather={k[1]}": {
        "launches": len(v),
        "session_ms": st.median(x["session_ms"] for x in v),
        "first_query_ms": st.median(x["first_query_ms"] for x in v),
        "session_range": [min(x["session_ms"] for x in v), max(x["session_ms"] for x in v)],
        "first_query_range": [min(x["first_query_ms"] for x in v), max(x["first_query_ms"] for x in v)],
    } for k, v in cold.items()}
    # warm: per build, per query, median ms (and the sum over the five query shapes)
    warm = collections.defaultdict(dict)
    for r in load("*warm-*.jsonl"):
        warm[f"{label(r)} feather={r['feather']}"][r["query"]] = {"ms": r["median_ms"], "exchanges": r["exchanges"]}
    for k, q in warm.items():
        q["sum of five shapes"] = {"ms": round(sum(v["ms"] for n, v in q.items() if n != "SELECT 1"), 1)}
    out["warm"] = warm
    out["suite"] = {f"{label(r)} {r['source']} feather={r['feather']}": {
        "total_s": round(r["total_ms"] / 1000, 1), "per_case_ms": r["per_case_ms"],
        "arrow_conf": r["arrow_conf"]} for r in load("*suite-*.jsonl")}
    out["pandas_io"] = {f"{label(r)} {r['mode']}": {"median_ms": r["median_ms"], "arrow_conf": r["arrow_conf"],
                                                    "rows": r["rows"]} for r in load("pandas-*.jsonl")}
    out["cache"] = {f"{label(r)} {r['serializer']}": {k: r[k] for k in ("build_ms", "cached_mb", "agg_ms", "toArrow_ms")}
                    for r in load("cache.jsonl")}
    out["pipelined"] = {f"{label(r)} {r['mode']} rows={r['rows']}": {
        "median_ms": r["median_ms"], "pipelined_exchanges": r["pipelined_exchanges"]} for r in load("pipelined.jsonl")}
    conn = collections.defaultdict(list)
    for r in load("connect-j*.jsonl"):
        conn["master" if r["spark"].startswith("5.0.0") else r["spark"]].append(r)
    out["connect_cold"] = {k: {"clients": len(v), "total_ms": st.median(x["total_ms"] for x in v),
                               "import_ms": st.median(x["import_ms"] for x in v),
                               "session_ms": st.median(x["session_ms"] for x in v),
                               "first_query_ms": st.median(x["first_query_ms"] for x in v)}
                           for k, v in conn.items()}
    reuse = collections.defaultdict(list)
    for r in load("reuse-j*.jsonl"):
        reuse["master" if r["spark"].startswith("5.0.0") else r["spark"]].append(r)
    out["reuse_local_connect"] = {k: {"first_launch_total_ms": v[0]["total_ms"], "later_launches": len(v) - 1,
                                      "later_total_ms": st.median(x["total_ms"] for x in v[1:]),
                                      "later_range": [min(x["total_ms"] for x in v[1:]), max(x["total_ms"] for x in v[1:])]}
                                  for k, v in reuse.items() if len(v) > 1}
    return out


def table():
    s = summary()
    lines = []
    for section, rows in s.items():
        lines.append(f"\n[{section}]")
        for k, v in rows.items():
            if section == "warm":
                v = {n: x["ms"] for n, x in v.items()}
            lines.append(f"  {k:42} {json.dumps(v)}")
    return "\n".join(lines)


if __name__ == "__main__":
    s = summary()
    json.dump(s, open(os.path.join(R, "summary.json"), "w"), indent=1)
    print(table())
