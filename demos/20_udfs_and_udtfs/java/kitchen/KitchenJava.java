package kitchen;

import static org.apache.spark.sql.functions.*;

import org.apache.spark.sql.Dataset;
import org.apache.spark.sql.Encoders;
import org.apache.spark.sql.Row;
import org.apache.spark.sql.SparkSession;
import org.apache.spark.sql.types.DataTypes;

public class KitchenJava {
  public static void main(String[] args) throws Exception {
    SparkSession spark = SparkSession.builder().appName("udfs-java").enableHiveSupport().getOrCreate();
    spark.sql(new String(java.nio.file.Files.readAllBytes(java.nio.file.Paths.get("sql/orders.sql"))).trim().replaceAll(";$", ""));

    // Scalar: register a UDF1 by name, then use it from SQL or the DataFrame API.
    spark.udf().register("slug_java", new Slug(), DataTypes.StringType);
    spark.sql("SELECT order_id, slug_java(regexp_extract(items, '^\\\\d+x([^;]*)', 1)) AS slug FROM orders ORDER BY order_id").show();

    // Aggregate: an Aggregator wrapped by functions.udaf.
    spark.udf().register("geomean_java", udaf(new GeoMean(), Encoders.DOUBLE()));
    spark.sql("SELECT customer, round(geomean_java(total), 2) AS geomean FROM orders GROUP BY customer ORDER BY customer").show();

    // Table: a Hive GenericUDTF, which needs Hive support on the session.
    spark.sql("CREATE TEMPORARY FUNCTION line_items_java AS 'kitchen.LineItemsUDTF'");
    Dataset<Row> items = spark.sql(
        "SELECT o.order_id, li.qty, li.dish FROM orders o LATERAL VIEW line_items_java(o.items) li AS qty, dish ORDER BY o.order_id");
    items.show();
    items.explain();
    spark.stop();
  }
}
