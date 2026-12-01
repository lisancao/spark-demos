package kitchen;

import org.apache.spark.sql.api.java.UDF1;

/** One row in, one value out. Runs inside the executor JVM, no Python worker. */
public class Slug implements UDF1<String, String> {
  @Override
  public String call(String s) {
    return s == null ? null : s.trim().replaceAll("[^A-Za-z]+", "-").toLowerCase();
  }
}
