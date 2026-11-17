//! A metric view queried from Rust over Spark Connect, then sliced in Polars and DuckDB.
//!
//! 1. The metric view's YAML (metrics/delivery_metrics.yaml) is registered in Spark's catalog.
//! 2. MEASURE() queries come back as Arrow and land in Polars.
//! 3. Polars slices one grain of the view, and rolls it up two ways: the additive parts
//!    (sessions, converted sessions) roll up to Spark's numbers; the ratio and the distinct count
//!    don't, because the definition of those measures lives in Spark.
//! 4. The other way to get the same number: pull the raw rows and rewrite the formula in Polars.
//! 5. DuckDB joins Spark's measures to data that exists only in this process.
//! 6. What DuckDB and Polars can see of a catalog on their own.
//!
//! Every cross-check prints PASS or FAIL. Numbers that differ on purpose print DIFFERS.

use std::error::Error;
use std::io::Cursor;
use std::time::Instant;

use arrow::array::{Float64Array, RecordBatch, StringArray};
use arrow::compute::concat_batches;
use arrow::datatypes::{DataType as ArrowType, Field, Schema};
use arrow::ipc::reader::FileReader;
use arrow::util::pretty::pretty_format_batches;
use duckdb::vtab::arrow::{ArrowBatchRegistration, ArrowVTab};
use duckdb::Connection;
use polars::prelude::*;
use spark_connect::row::Value;
use spark_connect::SparkSession;
use std::sync::Arc;

const VIEW: &str = "delivery_metrics";

fn section(title: &str) {
    println!("\n== {title}");
}

fn check(name: &str, ok: bool, detail: impl std::fmt::Display) {
    println!("  {}  {name}: {detail}", if ok { "PASS" } else { "FAIL" });
}

fn differs(name: &str, local: impl std::fmt::Display, spark: impl std::fmt::Display) {
    println!("  DIFFERS  {name}: {local} (Spark: {spark})");
}

fn main() -> Result<(), Box<dyn Error>> {
    let remote = std::env::var("SPARK_REMOTE").unwrap_or_else(|_| "sc://localhost:15017".into());
    let data = std::env::var("DEMO_DATA").unwrap_or_else(|_| "/demo/data".into());
    let spark = SparkSession::builder().remote(&remote).get_or_create()?;
    println!("Spark {} at {remote}", spark.version()?);
    println!("DuckDB {}  polars {}", duckdb_version()?, polars::VERSION);

    // ------------------------------------------------------------ 1. register the definition
    section("1. Register the metric view in Spark's catalog (from the YAML file, once)");
    let yaml = std::fs::read_to_string(concat!(env!("CARGO_MANIFEST_DIR"), "/metrics/delivery_metrics.yaml"))?;
    spark
        .sql(&format!(
            "CREATE TABLE IF NOT EXISTS default.sessions USING parquet LOCATION '{data}/sessions.parquet'"
        ))?
        .collect()?;
    // CREATE OR REPLACE doesn't replace an existing metric view, so drop it first.
    spark.sql(&format!("DROP VIEW IF EXISTS default.{VIEW}"))?.collect()?;
    spark
        .sql(&format!("CREATE VIEW default.{VIEW} WITH METRICS LANGUAGE YAML AS $${yaml}$$"))?
        .collect()?;
    spark.sql(&format!("DESCRIBE TABLE default.{VIEW}"))?.show(10)?;
    let extended = spark.sql(&format!("DESCRIBE TABLE EXTENDED default.{VIEW}"))?.collect()?;
    for row in &extended {
        let key = row.get(0).and_then(Value::as_str).unwrap_or("");
        if key == "Type" || key == "Language" {
            println!("  {key}: {}", row.get(1).and_then(Value::as_str).unwrap_or("?"));
        }
    }

    // ------------------------------------------------------------ 2. MEASURE() into Polars
    section("2. MEASURE() over Connect, as Arrow, into Polars");
    let month = spark_polars(
        &spark,
        &format!(
            "SELECT MEASURE(total_sessions) AS sessions, MEASURE(converted_sessions) AS converted,
                    MEASURE(conversion_rate) AS conversion_rate, MEASURE(active_users) AS active_users
             FROM default.{VIEW}"
        ),
    )?;
    println!("The whole month\n{month}");
    let spark_sessions = month.column("sessions")?.i64()?.get(0).unwrap();
    let spark_converted = month.column("converted")?.i64()?.get(0).unwrap();
    let spark_rate = month.column("conversion_rate")?.f64()?.get(0).unwrap();
    let spark_active = month.column("active_users")?.i64()?.get(0).unwrap();

    let by_region = spark_polars(
        &spark,
        &format!(
            "SELECT region, MEASURE(total_sessions) AS sessions, MEASURE(converted_sessions) AS converted,
                    MEASURE(conversion_rate) AS conversion_rate, MEASURE(active_users) AS active_users
             FROM default.{VIEW} GROUP BY region ORDER BY sessions DESC"
        ),
    )?;
    println!("By region\n{by_region}");

    // ------------------------------------------------------------ 3. slice one grain in Polars
    section("3. One grain (region x day) in Polars: slice it, then roll it up");
    let t = Instant::now();
    let grain_ipc = spark
        .sql(&format!(
            "SELECT region, session_date, MEASURE(total_sessions) AS sessions,
                    MEASURE(converted_sessions) AS converted,
                    MEASURE(conversion_rate) AS conversion_rate, MEASURE(active_users) AS active_users
             FROM default.{VIEW} GROUP BY region, session_date"
        ))?
        .to_arrow()?;
    let grain_ms = t.elapsed().as_secs_f64() * 1000.0;
    let grain = ipc_to_polars(&grain_ipc)?;
    println!(
        "  {} rows, {:.1} KiB of Arrow IPC, {grain_ms:.0} ms",
        grain.height(),
        grain_ipc.len() as f64 / 1024.0
    );

    // Slicing: metro's three worst days. Every value is one of Spark's, picked out locally.
    let worst = grain
        .clone()
        .lazy()
        .filter(col("region").eq(lit("metro")))
        .sort(["conversion_rate"], SortMultipleOptions::default())
        .limit(3)
        .select([col("session_date"), col("sessions"), col("conversion_rate")])
        .collect()?;
    println!("Metro's three worst days (Polars)\n{worst}");
    let spark_worst = spark
        .sql(&format!(
            "SELECT session_date, MEASURE(conversion_rate) AS r FROM default.{VIEW}
             WHERE region = 'metro' GROUP BY session_date ORDER BY r LIMIT 3"
        ))?
        .collect()?;
    let same_days = (0..3).all(|i| {
        worst.column("session_date").unwrap().str().unwrap().get(i)
            == spark_worst[i].get(0).and_then(Value::as_str)
            && (worst.column("conversion_rate").unwrap().f64().unwrap().get(i).unwrap()
                - spark_worst[i].get(1).and_then(Value::as_f64).unwrap())
            .abs()
                < 1e-12
    });
    check("Polars slice == Spark's own query for the same days", same_days, "3 days, same order and rates");

    // Rolling up: the additive measures add up; the ratio and the distinct count don't.
    let rolled = grain
        .clone()
        .lazy()
        .select([
            col("sessions").sum().alias("sessions"),
            col("converted").sum().alias("converted"),
            (col("converted").sum().cast(DataType::Float64) / col("sessions").sum().cast(DataType::Float64))
                .alias("rate_from_parts"),
            col("conversion_rate").mean().alias("mean_of_rates"),
            col("active_users").sum().alias("summed_active_users"),
        ])
        .collect()?;
    println!("Rolled up in Polars\n{rolled}");
    let local_sessions = rolled.column("sessions")?.i64()?.get(0).unwrap();
    let local_converted = rolled.column("converted")?.i64()?.get(0).unwrap();
    let rate_from_parts = rolled.column("rate_from_parts")?.f64()?.get(0).unwrap();
    let mean_of_rates = rolled.column("mean_of_rates")?.f64()?.get(0).unwrap();
    let summed_active = rolled.column("summed_active_users")?.i64()?.get(0).unwrap();
    check("sum(sessions) == MEASURE(total_sessions)", local_sessions == spark_sessions, local_sessions);
    check("sum(converted) == MEASURE(converted_sessions)", local_converted == spark_converted, local_converted);
    check(
        "sum(converted) / sum(sessions) == MEASURE(conversion_rate)",
        (rate_from_parts - spark_rate).abs() < 1e-12,
        format!("{rate_from_parts:.4}"),
    );
    differs("mean of the region-day rates", format!("{mean_of_rates:.4}"), format!("{spark_rate:.4}"));
    differs("sum of region-day active users", summed_active, spark_active);

    // ------------------------------------------------------------ 4. the raw-rows alternative
    section("4. The other way: pull the raw rows and rewrite the measures in Polars");
    let t = Instant::now();
    let raw_ipc = spark
        .sql("SELECT user_id, region, session_date, converted FROM default.sessions")?
        .to_arrow()?;
    let raw_ms = t.elapsed().as_secs_f64() * 1000.0;
    let raw = ipc_to_polars(&raw_ipc)?;
    println!(
        "  {} rows, {:.1} KiB of Arrow IPC, {raw_ms:.0} ms",
        raw.height(),
        raw_ipc.len() as f64 / 1024.0
    );
    // The measures from the YAML, written a second time, in Polars.
    let mine = raw
        .clone()
        .lazy()
        .select([
            len().cast(DataType::Int64).alias("sessions"),
            (col("converted").cast(DataType::Int64).sum().cast(DataType::Float64)
                / len().cast(DataType::Float64))
            .alias("conversion_rate"),
            col("user_id").n_unique().cast(DataType::Int64).alias("active_users"),
        ])
        .collect()?;
    println!("{mine}");
    let my_rate = mine.column("conversion_rate")?.f64()?.get(0).unwrap();
    let my_active = mine.column("active_users")?.i64()?.get(0).unwrap();
    check("Polars rate from raw rows == MEASURE(conversion_rate)", (my_rate - spark_rate).abs() < 1e-12, format!("{my_rate:.4}"));
    check("Polars n_unique(user_id) == MEASURE(active_users)", my_active == spark_active, my_active);
    println!(
        "  raw rows: {:.0}x the bytes of the region x day grain",
        raw_ipc.len() as f64 / grain_ipc.len() as f64
    );

    // ------------------------------------------------------------ 5. DuckDB
    section("5. DuckDB: Spark's measures joined to data only this process has");
    let db = Connection::open_in_memory()?;
    db.register_table_function::<ArrowVTab>("arrow")?;
    let region_rb = ipc_to_batch(
        &spark
            .sql(&format!(
                "SELECT region, MEASURE(converted_sessions) AS converted, MEASURE(active_users) AS active_users
                 FROM default.{VIEW} GROUP BY region"
            ))?
            .to_arrow()?,
    )?;
    let _measures = arrow_view(&db, "region_measures", region_rb)?;
    // This month's promo spend per region, from a spreadsheet the client has and Spark doesn't.
    let _spend = arrow_view(&db, "promo_spend", promo_spend()?)?;
    let mut stmt = db.prepare(
        "SELECT m.region, s.spend, m.converted, m.active_users,
                round(s.spend / m.converted, 2)    AS spend_per_conversion,
                round(s.spend / m.active_users, 2) AS spend_per_active_user
         FROM region_measures m JOIN promo_spend s USING (region)
         ORDER BY spend_per_conversion DESC",
    )?;
    let joined: Vec<RecordBatch> = stmt.query_arrow([])?.collect();
    println!("{}", pretty_format_batches(&joined)?);
    let duck_converted: i64 = db.query_row("SELECT sum(converted) FROM region_measures", [], |r| r.get(0))?;
    check("DuckDB sum(converted) == MEASURE(converted_sessions)", duck_converted == spark_converted, duck_converted);

    // ------------------------------------------------------------ 6. catalogs without Spark
    section("6. What DuckDB and Polars see of a catalog on their own");
    // DuckDB reaches table formats through extensions; neither knows Spark's metric view YAML.
    for ext in ["iceberg", "uc_catalog"] {
        let r = db.execute_batch(&format!("INSTALL {ext}; LOAD {ext};"));
        match r {
            Ok(()) => println!("  DuckDB: INSTALL/LOAD {ext}: ok"),
            Err(e) => println!("  DuckDB: INSTALL/LOAD {ext}: {}", short(&e)),
        }
    }
    let mut stmt = db.prepare(
        "SELECT extension_name, loaded, installed FROM duckdb_extensions()
         WHERE loaded ORDER BY 1",
    )?;
    let exts: Vec<RecordBatch> = stmt.query_arrow([])?.collect();
    println!("{}", pretty_format_batches(&exts)?);

    // DuckDB attaching the same Unity Catalog server: it reaches tables through the catalog's
    // REST API and reads Delta files, so it sees tables, never Spark's metric views.
    if let Ok(url) = std::env::var("UC_URL") {
        let attach = db.execute_batch(&format!(
            "INSTALL delta; LOAD delta;
             CREATE SECRET (TYPE UC, TOKEN 'not-used', ENDPOINT '{url}', AWS_REGION 'us-east-1');
             ATTACH 'unity' AS uc (TYPE UC_CATALOG);"
        ));
        println!("  DuckDB ATTACH 'unity' (TYPE UC_CATALOG): {}", attach.map_or_else(|e| short(&e), |_| "ok".into()));
        for t in ["uc.default.numbers"] {
            match db.query_row(&format!("SELECT count(*) FROM {t}"), [], |r| r.get::<_, i64>(0)) {
                Ok(n) => println!("  DuckDB SELECT count(*) FROM {t}: {n}"),
                Err(e) => println!("  DuckDB SELECT count(*) FROM {t}: {}", short(&e)),
            }
        }
    }

    // polars-io's Unity Catalog client, against a Unity Catalog OSS server if UC_URL is set.
    match std::env::var("UC_URL") {
        Ok(url) => unity_catalog(&url)?,
        Err(_) => println!("  Polars: UC_URL not set, skipping the Unity Catalog client"),
    }
    Ok(())
}

/// polars-io's Unity Catalog REST client: catalogs, schemas, and what it knows about each table.
fn unity_catalog(url: &str) -> Result<(), Box<dyn Error>> {
    use polars_io::catalog::unity::client::CatalogClientBuilder;
    let client = CatalogClientBuilder::new().with_workspace_url(url).build()?;
    let rt = tokio::runtime::Runtime::new()?;
    rt.block_on(async {
        for cat in client.list_catalogs().await? {
            println!("  Polars (Unity Catalog at {url}): catalog {}", cat.name);
            // UC OSS ships sample tables in `default`; list those only.
            for ns in client.list_namespaces(&cat.name).await?.into_iter().filter(|n| n.name == "default") {
                for t in client.list_tables(&cat.name, &ns.name).await? {
                    println!(
                        "    {}.{}.{}: {:?}, {:?}, {} columns, location {}",
                        cat.name,
                        ns.name,
                        t.name,
                        t.table_type,
                        t.data_source_format,
                        t.columns.as_ref().map_or(0, |c| c.len()),
                        t.storage_location.as_deref().unwrap_or("-"),
                    );
                }
            }
        }
        Ok::<_, Box<dyn Error>>(())
    })
}

/// Run a query over Connect and read the Arrow IPC result into Polars.
fn spark_polars(spark: &SparkSession, sql: &str) -> Result<polars::prelude::DataFrame, Box<dyn Error>> {
    Ok(ipc_to_polars(&spark.sql(sql)?.to_arrow()?)?)
}

fn ipc_to_polars(ipc: &[u8]) -> PolarsResult<polars::prelude::DataFrame> {
    IpcReader::new(Cursor::new(ipc)).finish()
}

/// The client's Arrow IPC file as one arrow-rs 60 RecordBatch (DuckDB 2.0's arrow major).
fn ipc_to_batch(ipc: &[u8]) -> Result<RecordBatch, Box<dyn Error>> {
    let reader = FileReader::try_new(Cursor::new(ipc), None)?;
    let schema = reader.schema();
    let batches: Vec<RecordBatch> = reader.collect::<Result<_, _>>()?;
    Ok(concat_batches(&schema, &batches)?)
}

/// Register a RecordBatch with DuckDB's Arrow table function and put a view over it. The view
/// works until the returned registration is dropped.
fn arrow_view(db: &Connection, name: &str, rb: RecordBatch) -> duckdb::Result<ArrowBatchRegistration> {
    let reg = ArrowBatchRegistration::new(rb);
    db.execute(&format!("SET VARIABLE {name}_batch = ?"), [&reg])?;
    db.execute_batch(&format!("CREATE VIEW {name} AS SELECT * FROM arrow(getvariable('{name}_batch'))"))?;
    Ok(reg)
}

fn promo_spend() -> Result<RecordBatch, Box<dyn Error>> {
    let schema = Schema::new(vec![
        Field::new("region", ArrowType::Utf8, false),
        Field::new("spend", ArrowType::Float64, false),
    ]);
    Ok(RecordBatch::try_new(
        Arc::new(schema),
        vec![
            Arc::new(StringArray::from(vec!["metro", "urban", "suburban", "rural", "remote"])),
            Arc::new(Float64Array::from(vec![12_000.0, 6_500.0, 3_000.0, 900.0, 400.0])),
        ],
    )?)
}

fn short(e: &dyn std::fmt::Display) -> String {
    let s = e.to_string().replace('\n', " ");
    s.chars().take(220).collect()
}

fn duckdb_version() -> duckdb::Result<String> {
    Connection::open_in_memory()?.query_row("SELECT version()", [], |r| r.get(0))
}
