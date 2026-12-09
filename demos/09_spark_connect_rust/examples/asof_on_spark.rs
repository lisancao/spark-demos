//! Two additions in the 4.3.0 crate, with DuckDB on the way in and Polars on the way out.
//!
//! 1. DuckDB builds a surge schedule for all twelve cities, and the client hands its Arrow
//!    batches to Spark with `create_dataframe_from_arrow` (4.3.0): no Rows on the way.
//! 2. Spark joins one city's orders (1.67M) to the schedule with `as_of_join` (4.3.0), server
//!    side, and the result is checked against DuckDB's ASOF JOIN from the main demo.
//! 3. All 20M orders get the same answer from an ordinary equi-join, because the schedule's
//!    blocks are regular (every six hours), and the daily rollup comes back into Polars.
//!
//! Needs the `orders` and `sfo_surge_daily` tables the main demo creates (run
//! `cargo run --release` once first, against the same server).
//!
//!   SPARK_REMOTE=sc://localhost:15002 cargo run --release --example asof_on_spark

use std::error::Error;
use std::io::Cursor;
use std::time::Instant;

use duckdb::Connection;
use polars::prelude::*;
use spark_connect::dataframe::AsOfJoinOptions;
use spark_connect::plan::{AsOfJoinDirection, AsOfJoinType};
use spark_connect::row::Value;
use spark_connect::{col, SparkSession};

fn main() -> Result<(), Box<dyn Error>> {
    let remote = std::env::var("SPARK_REMOTE").unwrap_or_else(|_| "sc://localhost:15002".into());
    let spark = SparkSession::builder().remote(&remote).get_or_create()?;
    // The schedule's blocks start at UTC midnight; anything that turns a timestamp into a day or
    // a block must do it in UTC, not in the server's local time zone.
    spark.conf().set("spark.sql.session.timeZone", "UTC")?;

    // ------------------------------------------------ 1. DuckDB -> Spark, as Arrow
    println!("== 1. DuckDB builds the surge schedule; Spark gets it as Arrow");
    // One multiplier per city per 6-hour block, from 2025-09-01 00:00 UTC for 30 days. The starts
    // come from epoch seconds: DuckDB's make_timestamptz would read the wall clock in the
    // machine's time zone, and Spark (correctly) receives the instant that produces. sfo gets the same
    // pattern as the main demo, so its numbers can be checked against DuckDB's ASOF JOIN there.
    let db = Connection::open_in_memory()?;
    let mut stmt = db.prepare(
        "SELECT city,
                to_timestamp(1756684800 + 21600 * block)                     AS starts_at,
                [1.0, 1.0, 1.25, 1.5][((block + shift) % 4) + 1]::DOUBLE    AS multiplier
         FROM range(120) t(block),
              (VALUES ('sfo',0),('lax',1),('sea',2),('nyc',3),('chi',0),('aus',1),
                      ('den',2),('pdx',3),('phx',0),('mia',1),('bos',2),('atl',3)) c(city, shift)",
    )?;
    let schedule: Vec<arrow::record_batch::RecordBatch> = stmt.query_arrow([])?.collect();
    println!("  DuckDB's Arrow schema: {}", schedule[0].schema());

    // DuckDB 2.0 speaks arrow-rs 60 and the 4.3.0 client arrow-rs 59, so the batches cross
    // as IPC stream bytes, which both read. Inside one arrow major this step goes away.
    let mut ipc = Vec::new();
    {
        let mut w = arrow::ipc::writer::StreamWriter::try_new(&mut ipc, &schedule[0].schema())?;
        for b in &schedule {
            w.write(b)?;
        }
        w.finish()?;
    }
    let batches: Vec<arrow59::record_batch::RecordBatch> =
        arrow59::ipc::reader::StreamReader::try_new(Cursor::new(ipc), None)?
            .collect::<Result<_, _>>()?;

    let t = Instant::now();
    let surge = spark.create_dataframe_from_arrow(batches, None)?;
    let n_surge = surge.count()?;
    println!("  create_dataframe_from_arrow + count: {n_surge} rows in {:.0} ms", ms(t));
    surge.print_schema()?;
    surge.limit(2).show(2)?;
    surge.create_or_replace_temp_view("surge")?;

    // ------------------------------------------------ 2. as_of_join, one city
    println!("\n== 2. Spark as_of_join: sfo's orders, each with the last surge block before it");
    // An as-of join keeps the key columns of both sides even when they share a name (PySpark's
    // _joinAsOf does the same), so the schedule's city gets its own name and is matched with `on`.
    let sfo_orders = spark
        .table("orders")?
        .filter(col("city").eq(spark_connect::lit_string("sfo")));
    let options = AsOfJoinOptions {
        on: Some(col("city").eq(col("surge_city"))),
        join_type: AsOfJoinType::Inner,
        direction: AsOfJoinDirection::Backward, // the last block that started at or before ts
        ..AsOfJoinOptions::new(col("ts"), col("starts_at"))
    };
    let sfo = sfo_orders.as_of_join(&surge.with_column_renamed("city", "surge_city"), options)?;
    sfo.create_or_replace_temp_view("sfo_surged")?;
    let t = Instant::now();
    let row = spark
        .sql("SELECT count(*), round(sum(amount * multiplier), 2) FROM sfo_surged")?
        .collect()?;
    println!("  as_of_join over 1.67M orders + sum: {:.0} ms", ms(t));
    let sfo_count = row[0].get(0).and_then(Value::as_i64).unwrap_or(-1);
    let sfo_surged = row[0].get(1).and_then(Value::as_f64).unwrap_or(f64::NAN);
    let duck = spark
        .sql("SELECT round(sum(surged_revenue), 2), sum(orders) FROM sfo_surge_daily")?
        .collect()?;
    let duck_surged = duck[0].get(0).and_then(Value::as_f64).unwrap_or(f64::NAN);
    let duck_count = duck[0].get(1).and_then(Value::as_i64).unwrap_or(-2);
    report(
        "sfo orders matched, Spark == DuckDB",
        sfo_count == duck_count,
        format!("{sfo_count} vs {duck_count}"),
    );
    report(
        "sfo surged revenue, Spark as_of_join == DuckDB ASOF JOIN",
        (sfo_surged - duck_surged).abs() < 0.05,
        format!("{sfo_surged:.2} vs {duck_surged:.2}"),
    );

    // ------------------------------------------------ 3. all cities, as an equi-join
    println!("\n== 3. Spark, all 20M orders: the blocks are regular, so an equi-join on the block");
    let daily = spark.sql(
        "SELECT o.city, to_date(o.ts) AS day, count(*) AS orders,
                round(sum(o.amount), 2) AS revenue,
                round(sum(o.amount * s.multiplier), 2) AS surged_revenue
         FROM orders o JOIN surge s
           ON o.city = s.city
          AND timestamp_seconds(floor(unix_seconds(o.ts) / 21600) * 21600) = s.starts_at
         GROUP BY o.city, to_date(o.ts)",
    )?;
    let t = Instant::now();
    let ipc = daily.to_arrow()?;
    println!("  join over 20M orders + daily rollup, to Arrow: {:.0} ms", ms(t));

    // ------------------------------------------------ 4. Spark -> Polars
    println!("\n== 4. Polars: the {}-byte result, best surge day per city", ipc.len());
    let daily = IpcReader::new(Cursor::new(ipc)).finish()?;
    let best = daily
        .clone()
        .lazy()
        .with_column((col_pl("surged_revenue") / col_pl("revenue")).alias("uplift"))
        .sort(["uplift"], SortMultipleOptions::default().with_order_descending(true))
        .group_by_stable([col_pl("city")])
        .agg([col_pl("day").first(), col_pl("uplift").first().round(4, RoundMode::HalfToEven)])
        .sort(["city"], Default::default())
        .collect()?;
    println!("{best}");

    let orders: i64 = daily.column("orders")?.sum_reduce()?.value().try_extract()?;
    let total = spark.table("orders")?.count()?;
    report("every order matched a surge block", orders == total, format!("{orders} of {total}"));
    let sfo_daily: f64 = daily
        .lazy()
        .filter(col_pl("city").eq(lit_pl("sfo")))
        .select([col_pl("surged_revenue").sum()])
        .collect()?
        .column("surged_revenue")?
        .f64()?
        .get(0)
        .unwrap_or(f64::NAN);
    report(
        "sfo surged revenue, equi-join == as_of_join",
        (sfo_daily - sfo_surged).abs() < 0.5,
        format!("{sfo_daily:.2} vs {sfo_surged:.2}"),
    );
    Ok(())
}

fn ms(t: Instant) -> f64 {
    t.elapsed().as_secs_f64() * 1000.0
}

fn report(name: &str, ok: bool, detail: String) {
    println!("  {}  {name}: {detail}", if ok { "PASS" } else { "FAIL" });
}

// polars and spark_connect both export `col` and `lit`; these name the polars ones.
fn col_pl(name: &str) -> Expr {
    polars::prelude::col(name)
}
fn lit_pl(v: &str) -> Expr {
    polars::prelude::lit(v)
}
