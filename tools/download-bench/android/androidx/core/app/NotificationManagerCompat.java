package androidx.core.app;
public class NotificationManagerCompat {
    public static NotificationManagerCompat from(android.content.Context c) { return new NotificationManagerCompat(); }
    public void cancel(int id) { }
    public void cancelAll() { }
    public void notify(int id, android.app.Notification n) { }
}
