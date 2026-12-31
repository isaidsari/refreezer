package android.os;
public class Message {
    public int what;
    private Bundle data = new Bundle();
    public static Message obtain(Handler h, int what) { Message m = new Message(); m.what = what; return m; }
    public void setData(Bundle b) { if (b != null) data = b; }
    public Bundle getData() { return data; }
}
