package kitchen;

import java.util.Arrays;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.apache.hadoop.hive.ql.exec.UDFArgumentException;
import org.apache.hadoop.hive.ql.metadata.HiveException;
import org.apache.hadoop.hive.ql.udf.generic.GenericUDTF;
import org.apache.hadoop.hive.serde2.objectinspector.ObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.ObjectInspectorFactory;
import org.apache.hadoop.hive.serde2.objectinspector.StructObjectInspector;
import org.apache.hadoop.hive.serde2.objectinspector.primitive.PrimitiveObjectInspectorFactory;

/** One row in, many rows out, on the JVM: Spark has no Java UDTF API of its own, so it's a Hive GenericUDTF. */
public class LineItemsUDTF extends GenericUDTF {
  private static final Pattern ITEM = Pattern.compile("\\s*(\\d+)x\\s+(.+?)\\s*$");

  @Override
  public StructObjectInspector initialize(ObjectInspector[] args) throws UDFArgumentException {
    return ObjectInspectorFactory.getStandardStructObjectInspector(
        Arrays.asList("qty", "dish"),
        Arrays.asList(PrimitiveObjectInspectorFactory.javaIntObjectInspector,
                      PrimitiveObjectInspectorFactory.javaStringObjectInspector));
  }

  @Override
  public void process(Object[] args) throws HiveException {
    if (args[0] == null) return;
    for (String part : args[0].toString().split(";")) {
      Matcher m = ITEM.matcher(part);
      if (m.matches()) forward(new Object[] {Integer.parseInt(m.group(1)), m.group(2).replaceAll("\\s+", " ")});
    }
  }

  @Override public void close() {}
}
