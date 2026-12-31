package android.database;
import java.util.List;
public class Cursor implements AutoCloseable {
    private final List<Object[]> rows;
    private int at = -1;
    public Cursor(List<Object[]> rows) { this.rows = rows; }
    public boolean moveToNext() { return ++at < rows.size(); }
    public int getCount() { return rows.size(); }
    public int getInt(int c) {
        Object v = rows.get(at)[c];
        //SQLite turns text that isn't a number into 0
        return v instanceof Integer ? (Integer) v : 0;
    }
    public String getString(int c) { Object v = rows.get(at)[c]; return v == null ? null : v.toString(); }
    public void close() { }
}
