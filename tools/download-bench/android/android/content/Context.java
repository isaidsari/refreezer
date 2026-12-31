package android.content;
import java.io.File;
/** The few things the download service asks the system for, backed by one folder. */
public class Context {
    public static final String POWER_SERVICE = "power", WIFI_SERVICE = "wifi", CONNECTIVITY_SERVICE = "connectivity";
    public static File root;
    private static final android.net.ConnectivityManager CONNECTIVITY = new android.net.ConnectivityManager();
    public Context getApplicationContext() { return this; }
    public Object getSystemService(String name) {
        switch (name) {
            case POWER_SERVICE: return new android.os.PowerManager();
            case WIFI_SERVICE: return new android.net.wifi.WifiManager();
            default: return CONNECTIVITY;
        }
    }
    public <T> T getSystemService(Class<T> c) {
        try { return c.getDeclaredConstructor().newInstance(); } catch (Exception e) { throw new RuntimeException(e); }
    }
    public File getCacheDir() { File f = new File(root, "cache"); f.mkdirs(); return f; }
    public File getExternalFilesDir(String type) { File f = new File(root, "files"); f.mkdirs(); return f; }
    public File getDatabasePath(String name) { return new File(root, name); }
    public Object startService(Intent i) { return null; }
}
