import Foundation
import SparkConnect

let spark = try await SparkSession.builder.getOrCreate()
print("Swift client -> Spark \(await spark.version)")

let query = """
SELECT MEASURE(total_sessions) AS sessions,
       MEASURE(converted_sessions) AS converted,
       MEASURE(conversion_rate) AS conversion_rate,
       MEASURE(active_users) AS active_users
FROM default.delivery_metrics
"""

let frame = try await spark.sql(query)
try await frame.show()

let rows = try await frame.collect()
guard rows.count == 1 else {
  fatalError("expected one row, got \(rows.count)")
}

let row = rows[0]
guard let sessions = try row.get("sessions") as? Int64,
      let converted = try row.get("converted") as? Int64,
      let rate = try row.get("conversion_rate") as? Double,
      let activeUsers = try row.get("active_users") as? Int64 else {
  fatalError("unexpected Spark result types")
}

guard sessions == 79_000,
      converted == 7_295,
      abs(rate - 0.09234177215189873) < 1e-12,
      activeUsers == 9_994 else {
  fatalError("metric values did not match the shared definition")
}

print(
  "PASS Swift MEASURE() == Rust/Python/JDBC/dashboard/agent: "
    + "\(sessions), \(converted), \(rate), \(activeUsers)"
)
await spark.stop()
