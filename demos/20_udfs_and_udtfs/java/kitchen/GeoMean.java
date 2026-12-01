package kitchen;

import org.apache.spark.sql.Encoder;
import org.apache.spark.sql.Encoders;
import org.apache.spark.sql.expressions.Aggregator;

/** Many rows in, one value out. The buffer is (sum of logs, count), so Spark can merge partial results. */
public class GeoMean extends Aggregator<Double, GeoMean.Buf, Double> {
  public static class Buf implements java.io.Serializable {
    private double logSum; private long n;
    public double getLogSum() { return logSum; } public void setLogSum(double v) { logSum = v; }
    public long getN() { return n; } public void setN(long v) { n = v; }
  }
  @Override public Buf zero() { return new Buf(); }
  @Override public Buf reduce(Buf b, Double x) { b.logSum += Math.log(x); b.n += 1; return b; }
  @Override public Buf merge(Buf a, Buf b) { a.logSum += b.logSum; a.n += b.n; return a; }
  @Override public Double finish(Buf b) { return Math.exp(b.logSum / b.n); }
  @Override public Encoder<Buf> bufferEncoder() { return Encoders.bean(Buf.class); }
  @Override public Encoder<Double> outputEncoder() { return Encoders.DOUBLE(); }
}
