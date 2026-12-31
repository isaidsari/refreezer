package android.content;
import java.util.LinkedHashMap;
public class ContentValues {
    public final LinkedHashMap<String, Object> values = new LinkedHashMap<>();
    public void put(String k, String v) { values.put(k, v); }
    public void put(String k, Integer v) { values.put(k, v); }
}
