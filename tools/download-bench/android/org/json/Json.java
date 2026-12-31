package org.json;
import java.util.*;
class Json {
    private final String s;
    private int p = 0;
    Json(String s) { if (s == null) throw new NullPointerException("json"); this.s = s; }
    Object parse() throws JSONException { ws(); if (p >= s.length()) throw new JSONException("End of input"); return value(); }
    private void ws() { while (p < s.length() && s.charAt(p) <= ' ') p++; }
    private char next() throws JSONException { ws(); if (p >= s.length()) throw new JSONException("End of input at " + p); return s.charAt(p++); }
    private Object value() throws JSONException {
        char c = next();
        if (c == '{') {
            JSONObject o = new JSONObject();
            c = next();
            if (c == '}') return o;
            while (true) {
                if (c != '"') throw new JSONException("Expected a name at " + p);
                String k = string();
                if (next() != ':') throw new JSONException("Expected ':' at " + p);
                o.map.put(k, value());
                c = next();
                if (c == '}') return o;
                if (c != ',') throw new JSONException("Unterminated object at " + p);
                c = next();
            }
        }
        if (c == '[') {
            JSONArray a = new JSONArray();
            if (next() == ']') return a;
            p--;
            while (true) {
                a.list.add(value());
                c = next();
                if (c == ']') return a;
                if (c != ',') throw new JSONException("Unterminated array at " + p);
            }
        }
        if (c == '"') return string();
        int start = p - 1;
        while (p < s.length() && ",]} \n\r\t".indexOf(s.charAt(p)) < 0) p++;
        String w = s.substring(start, p);
        switch (w) {
            case "null": return JSONObject.NULL;
            case "true": return true;
            case "false": return false;
        }
        try {
            if (w.indexOf('.') < 0 && w.indexOf('e') < 0) {
                long l = Long.parseLong(w);
                return (int) l == l ? (Object) (int) l : (Object) l;
            }
            return Double.valueOf(w);
        } catch (NumberFormatException e) {
            throw new JSONException("Unexpected value " + w + " at " + start);
        }
    }
    private String string() throws JSONException {
        StringBuilder b = new StringBuilder();
        while (p < s.length()) {
            char c = s.charAt(p++);
            if (c == '"') return b.toString();
            if (c != '\\') { b.append(c); continue; }
            c = s.charAt(p++);
            switch (c) {
                case 'n': b.append('\n'); break;
                case 't': b.append('\t'); break;
                case 'r': b.append('\r'); break;
                case 'b': b.append('\b'); break;
                case 'f': b.append('\f'); break;
                case 'u': b.append((char) Integer.parseInt(s.substring(p, p + 4), 16)); p += 4; break;
                default: b.append(c);
            }
        }
        throw new JSONException("Unterminated string at " + p);
    }
    static String write(Object o) {
        StringBuilder b = new StringBuilder();
        write(b, o);
        return b.toString();
    }
    private static void write(StringBuilder b, Object o) {
        if (o instanceof JSONObject) {
            b.append('{');
            String sep = "";
            for (Map.Entry<String, Object> e : ((JSONObject) o).map.entrySet()) {
                b.append(sep);
                quote(b, e.getKey());
                b.append(':');
                write(b, e.getValue());
                sep = ",";
            }
            b.append('}');
        } else if (o instanceof JSONArray) {
            b.append('[');
            String sep = "";
            for (Object v : ((JSONArray) o).list) { b.append(sep); write(b, v); sep = ","; }
            b.append(']');
        } else if (o instanceof String) quote(b, (String) o);
        else b.append(o);
    }
    private static void quote(StringBuilder b, String s) {
        b.append('"');
        for (char c : s.toCharArray()) {
            if (c == '"' || c == '\\') b.append('\\').append(c);
            else if (c < 0x20) b.append(String.format("\\u%04x", (int) c));
            else b.append(c);
        }
        b.append('"');
    }
}
