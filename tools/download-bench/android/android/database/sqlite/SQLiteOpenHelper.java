package android.database.sqlite;
import android.content.Context;
public abstract class SQLiteOpenHelper {
    public static SQLiteDatabase db = new SQLiteDatabase();
    public SQLiteOpenHelper(Context c, String name, Object factory, int version) { }
    public abstract void onCreate(SQLiteDatabase db);
    public abstract void onUpgrade(SQLiteDatabase db, int o, int n);
    public void onDowngrade(SQLiteDatabase db, int o, int n) { }
    public void onOpen(SQLiteDatabase db) { }
    public SQLiteDatabase getWritableDatabase() { onOpen(db); return db; }
}
