// Scala: the same three shapes, compiled into the demo jar (bin/build.sh) and run with
//   spark-submit --class kitchen.KitchenScala jars/kitchen-udfs.jar
package kitchen

import org.apache.spark.sql.{Encoder, Encoders, SparkSession}
import org.apache.spark.sql.expressions.Aggregator
import org.apache.spark.sql.functions._

case class LogBuf(logSum: Double, n: Long)

object KitchenScala {
  // Aggregate: an Aggregator with a (sum of logs, count) buffer, so Spark can merge partial results.
  object GeoMean extends Aggregator[Double, LogBuf, Double] {
    def zero = LogBuf(0, 0)
    def reduce(b: LogBuf, x: Double) = LogBuf(b.logSum + math.log(x), b.n + 1)
    def merge(a: LogBuf, b: LogBuf) = LogBuf(a.logSum + b.logSum, a.n + b.n)
    def finish(b: LogBuf) = math.exp(b.logSum / b.n)
    def bufferEncoder: Encoder[LogBuf] = Encoders.product[LogBuf]
    def outputEncoder: Encoder[Double] = Encoders.scalaDouble
  }

  private val Item = """\s*(\d+)x\s+(.+?)\s*""".r

  def main(args: Array[String]): Unit = {
    val spark = SparkSession.builder().appName("udfs-scala").getOrCreate()
    spark.sql(scala.io.Source.fromFile("sql/orders.sql").mkString.trim.stripSuffix(";"))
    val orders = spark.table("orders")
    val firstItem = regexp_extract(col("items"), """^\d+x([^;]*)""", 1)

    // Scalar: functions.udf wraps a plain Scala function. It runs in the executor JVM.
    val slug = udf((s: String) => s.trim.replaceAll("[^A-Za-z]+", "-").toLowerCase)
    spark.udf.register("slug_scala", slug)
    orders.select(col("order_id"), slug(firstItem).as("slug")).orderBy("order_id").show()

    val geomean = udaf(GeoMean)
    orders.groupBy("customer").agg(round(geomean(col("total")), 2).as("geomean"))
      .orderBy("customer").show()

    // Table: Scala has no UDTF API. A UDF returning an array of structs, exploded, does the job.
    val lineItems = udf((items: String) => items.split(";").toSeq.collect {
      case Item(qty, dish) => (qty.toInt, dish.split("\\s+").mkString(" "))
    })
    val items = orders
      .select(col("order_id"), explode(lineItems(col("items"))).as("li"))
      .select(col("order_id"), col("li._1").as("qty"), col("li._2").as("dish"))
      .orderBy("order_id")
    items.show()
    items.explain()
    spark.stop()
  }
}
