package android.net.wifi;
public class WifiManager {
    public static final int WIFI_MODE_FULL_HIGH_PERF = 3;
    public WifiLock createWifiLock(int mode, String tag) { return new WifiLock(); }
    public static class WifiLock {
        boolean held;
        public void setReferenceCounted(boolean b) { }
        public void acquire() { held = true; }
        public void release() { held = false; }
        public boolean isHeld() { return held; }
    }
}
