package android.database.sqlite;
import android.content.ContentValues;
import android.database.Cursor;
import java.util.*;
/** Only the Downloads table and the queries the service uses, in memory. */
public class SQLiteDatabase {
    static final List<String> COLUMNS = Arrays.asList("id", "path", "private", "quality", "state", "trackId", "md5origin",
            "mediaVersion", "title", "image", "trackToken", "streamTrackId");
    final TreeMap<Integer, Object[]> rows = new TreeMap<>();
    public void execSQL(String sql) { }
    public void beginTransaction() { }
    public void setTransactionSuccessful() { }
    public void endTransaction() { }
    public boolean isOpen() { return true; }
    public boolean isReadOnly() { return false; }
    public synchronized Cursor query(String table, String[] cols, String where, String[] args, String g, String h, String o) {
        return new Cursor(new ArrayList<>(rows.values()));
    }
    public synchronized long insert(String table, String hack, ContentValues v) {
        int id = rows.isEmpty() ? 1 : rows.lastKey() + 1;
        Object[] row = new Object[COLUMNS.size()];
        row[0] = id;
        for (Map.Entry<String, Object> e : v.values.entrySet()) row[COLUMNS.indexOf(e.getKey())] = e.getValue();
        rows.put(id, row);
        return id;
    }
    public synchronized int update(String table, ContentValues v, String where, String[] args) {
        if (!where.equals("id == ?")) throw new UnsupportedOperationException(where);
        Object[] row = rows.get(Integer.parseInt(args[0]));
        if (row == null) return 0;
        for (Map.Entry<String, Object> e : v.values.entrySet()) row[COLUMNS.indexOf(e.getKey())] = e.getValue();
        return 1;
    }
    public synchronized int delete(String table, String where, String[] args) {
        int before = rows.size();
        if (where.startsWith("state == ?")) {
            String keep = "," + where.replaceAll(".*\\(|\\).*", "") + ",";
            rows.values().removeIf(r -> r[4].toString().equals(args[0]) && !keep.contains("," + r[0] + ","));
        }
        else for (String a : args) rows.remove(Integer.parseInt(a));
        return before - rows.size();
    }
}
