package org.json;
import java.util.*;
public class JSONArray {
    final List<Object> list = new ArrayList<>();
    public JSONArray() { }
    public JSONArray(Collection<?> c) { for (Object o : c) list.add(JSONObject.wrap(o)); }
    public JSONArray(String s) throws JSONException { list.addAll(((JSONArray) new Json(s).parse()).list); }
    public JSONArray put(Object o) { list.add(o); return this; }
    public int length() { return list.size(); }
    public Object opt(int i) { return i < 0 || i >= list.size() ? null : list.get(i); }
    public JSONObject optJSONObject(int i) { Object o = opt(i); return o instanceof JSONObject ? (JSONObject) o : null; }
    public Object get(int i) throws JSONException { Object o = opt(i); if (o == null) throw new JSONException("No value at " + i); return o; }
    public String getString(int i) throws JSONException { return String.valueOf(get(i)); }
    public JSONObject getJSONObject(int i) throws JSONException {
        JSONObject o = optJSONObject(i);
        if (o == null) throw new JSONException("Value at " + i + " is not a JSONObject");
        return o;
    }
    @Override public String toString() { return Json.write(this); }
}
