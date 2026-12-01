# Film: one metric view from Rust and Swift into Polars and DuckDB (terminal)

**Story.** A metric view is one definition in Spark's catalog. The Rust program registers it,
asks for its measures over Spark Connect, and hands the Arrow results to Polars and DuckDB; the
Swift client asks for the same view and gets the same four numbers. The film follows the
program's sections, each opened on its code and run beside it; Swift comes last here, third in
the post. VO lines are drafts written from the post and checked against the code and `NOTES.md`.

**Tape:** `metric_views_rust.tape`. **Needs:** `docker compose up -d --wait`, `cargo build
--release`, the `swift:6.4` image with `swift/.build` built once by `./verify-swift.sh`.
`run.sh` runs the real program and prints the connection line plus one section.

## Beats

| beat | shows | VO | zoom |
|---|---|---|---|
| `define` | `metrics/delivery_metrics.yaml`, `:Run 1`; the DESCRIBE table, `Type: METRIC_VIEW` | Draft: The definition is a YAML file: a source table, two dimensions, and four measures with no grouping attached. The Rust program registers it in Spark's catalog, and Spark describes it back as a metric view. | |
| `measure` | `src/main.rs` on section 2's `MEASURE()` queries, `:Run 2`; the month and by-region tables | Draft: Rust sends MEASURE over Spark Connect. Spark expands each measure for the grain in the query, the whole month and then by region, and the rows come back as Arrow, straight into Polars. | |
| `grain` | `src/main.rs` on the roll-up, `:Run 3`; PASS lines, then the two DIFFERS lines | Draft: One grain, region by day. Polars slices it and gets Spark's own answer. Rolled up, the counts add up and the rate rebuilt from its parts matches; the mean of the rates and the summed distinct users don't. | |
| `raw` | `src/main.rs` on the measures rewritten in Polars, `:Run 4`; two PASS lines and the bytes ratio | Draft: Or pull every session row and write the measures again in Polars. The numbers match, but the formula now lives in two places, and the client moves far more bytes. | |
| `duckdb` | `src/main.rs` on the DuckDB join, `:Run 5` below the code (the table is too wide to sit beside it); the spend table and its PASS line | Draft: DuckDB joins Spark's measures to a promo spend table that only this process has. Spark guarantees the measures; the join is the client's own work. | |
| `swift` | `swift/Sources/MetricViewsSwift/main.swift` on the query, `:Run`; the table and the PASS line | Draft: And the same catalog object from Apache's Swift client: the same query, and the same four numbers. | |

## What has to be readable

- `define`: the measures in the YAML; `Type: METRIC_VIEW`, `Language: YAML`.
- `measure`: 79000, 7295, 0.092342, 9994; the five region rows.
- `grain`: the three PASS lines of the roll-up and both DIFFERS lines.
- `raw`: `79000 rows`, both PASS lines, `279x the bytes`.
- `duckdb`: the joined table and `PASS  DuckDB sum(converted)`.
- `swift`: `0.09234177215189873` and the Swift PASS line.
