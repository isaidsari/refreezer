package android.os;
import java.util.*;
public class Bundle {
    final Map<String, Object> m = new HashMap<>();
    public void putString(String k, String v) { m.put(k, v); }
    public void putInt(String k, int v) { m.put(k, v); }
    public void putLong(String k, long v) { m.put(k, v); }
    public void putBoolean(String k, boolean v) { m.put(k, v); }
    public void putParcelableArrayList(String k, ArrayList<Bundle> v) { m.put(k, v); }
    public String getString(String k) { return (String) m.get(k); }
    public int getInt(String k) { return m.get(k) == null ? 0 : (Integer) m.get(k); }
    public long getLong(String k) { return m.get(k) == null ? 0 : (Long) m.get(k); }
    public boolean getBoolean(String k) { return m.get(k) != null && (Boolean) m.get(k); }
    @SuppressWarnings("unchecked") public ArrayList<Bundle> getList(String k) { return (ArrayList<Bundle>) m.get(k); }
}
