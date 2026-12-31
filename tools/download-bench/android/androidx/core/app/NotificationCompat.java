package androidx.core.app;
public class NotificationCompat {
    public static final int PRIORITY_MIN = -2;
    public static class Builder {
        public Builder(android.content.Context c, String channel) { }
        public Builder setContentTitle(CharSequence s) { return this; }
        public Builder setContentText(CharSequence s) { return this; }
        public Builder setSmallIcon(int i) { return this; }
        public Builder setPriority(int i) { return this; }
        public Builder setOngoing(boolean b) { return this; }
        public Builder setProgress(int max, int p, boolean i) { return this; }
        public android.app.Notification build() { return new android.app.Notification(); }
    }
}
