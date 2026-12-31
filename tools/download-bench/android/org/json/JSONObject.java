package org.json;
import java.util.*;
/** Stand-in for Android's own org.json, same results for the calls the app makes. */
public class JSONObject {
    public static final Object NULL = new Object() { @Override public String toString() { return "null"; } };
    final LinkedHashMap<String, Object> map = new LinkedHashMap<>();
    public JSONObject() { }
    public JSONObject(Map<?, ?> m) { for (Map.Entry<?, ?> e : m.entrySet()) map.put(e.getKey().toString(), wrap(e.getValue())); }
    public JSONObject(String s) throws JSONException {
        Object o = new Json(s).parse();
        if (!(o instanceof JSONObject)) throw new JSONException("Not a JSONObject");
        map.putAll(((JSONObject) o).map);
    }
    static Object wrap(Object o) {
        if (o == null) return NULL;
        if (o instanceof Map) return new JSONObject((Map<?, ?>) o);
        if (o instanceof Collection) return new JSONArray((Collection<?>) o);
        return o;
    }
    public JSONObject put(String k, Object v) { if (v == null) map.remove(k); else map.put(k, v); return this; }
    public boolean has(String k) { return map.containsKey(k); }
    public boolean isNull(String k) { Object v = map.get(k); return v == null || v == NULL; }
    public Object opt(String k) { return map.get(k); }
    public Iterator<String> keys() { return map.keySet().iterator(); }
    public int length() { return map.size(); }
    public Object get(String k) throws JSONException { Object v = map.get(k); if (v == null) throw new JSONException("No value for " + k); return v; }
    private JSONException type(String k, String t) { return new JSONException("Value at " + k + " is not a " + t); }
    public String getString(String k) throws JSONException { return String.valueOf(get(k)); }
    public JSONObject getJSONObject(String k) throws JSONException { Object v = get(k); if (v instanceof JSONObject) return (JSONObject) v; throw type(k, "JSONObject"); }
    public JSONArray getJSONArray(String k) throws JSONException { Object v = get(k); if (v instanceof JSONArray) return (JSONArray) v; throw type(k, "JSONArray"); }
    public boolean getBoolean(String k) throws JSONException { Object v = get(k); if (v instanceof Boolean) return (Boolean) v; throw type(k, "boolean"); }
    public int getInt(String k) throws JSONException { Double d = number(get(k)); if (d == null) throw type(k, "int"); return d.intValue(); }
    public long getLong(String k) throws JSONException { Object v = get(k); if (v instanceof Long) return (Long) v; Double d = number(v); if (d == null) throw type(k, "long"); return d.longValue(); }
    private static Double number(Object v) {
        if (v instanceof Number) return ((Number) v).doubleValue();
        try { return v instanceof String ? Double.valueOf((String) v) : null; } catch (NumberFormatException e) { return null; }
    }
    public String optString(String k) { return optString(k, ""); }
    public String optString(String k, String d) { Object v = map.get(k); return v == null ? d : String.valueOf(v); }
    public JSONObject optJSONObject(String k) { Object v = map.get(k); return v instanceof JSONObject ? (JSONObject) v : null; }
    public JSONArray optJSONArray(String k) { Object v = map.get(k); return v instanceof JSONArray ? (JSONArray) v : null; }
    public int optInt(String k) { return optInt(k, 0); }
    public int optInt(String k, int d) { Double n = number(map.get(k)); return n == null ? d : n.intValue(); }
    public long optLong(String k, long d) { Double n = number(map.get(k)); return n == null ? d : n.longValue(); }
    public double optDouble(String k, double d) { Double n = number(map.get(k)); return n == null ? d : n; }
    public boolean optBoolean(String k) { return optBoolean(k, false); }
    public boolean optBoolean(String k, boolean d) { Object v = map.get(k); return v instanceof Boolean ? (Boolean) v : d; }
    @Override public String toString() { return Json.write(this); }
}
