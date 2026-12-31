package android.os;
public class PowerManager {
    public static final int PARTIAL_WAKE_LOCK = 1;
    public WakeLock newWakeLock(int flags, String tag) { return new WakeLock(); }
    public static class WakeLock {
        boolean held;
        public void setReferenceCounted(boolean b) { }
        public void acquire() { held = true; }
        public void release() { held = false; }
        public boolean isHeld() { return held; }
    }
}
