package android.util;
public class Log {
    public static final boolean SHOW = System.getenv("BENCH_LOG") != null;
    static int p(String l, String t, String m) { if (SHOW) System.out.println(l + "/" + t + ": " + m); return 0; }
    public static int d(String t, String m) { return p("D", t, m); }
    public static int i(String t, String m) { return p("I", t, m); }
    public static int w(String t, String m) { return p("W", t, m); }
    public static int e(String t, String m) { return p("E", t, m); }
}
