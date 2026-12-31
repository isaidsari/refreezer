package android.content;
public class Intent {
    public Object messenger;
    public Intent() { }
    public Intent(Context c, Class<?> cls) { }
    public boolean hasExtra(String k) { return messenger != null; }
    @SuppressWarnings("unchecked") public <T> T getParcelableExtra(String k) { return (T) messenger; }
}
