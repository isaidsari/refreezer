package android.app;
import android.content.Context;
import android.content.Intent;
import android.os.IBinder;
public abstract class Service extends Context {
    public static final int START_STICKY = 1;
    public void onCreate() { }
    public void onDestroy() { }
    public int onStartCommand(Intent i, int flags, int startId) { return START_STICKY; }
    public void onTimeout(int startId, int fgsType) { }
    public abstract IBinder onBind(Intent intent);
    public final void startForeground(int id, Notification n) { }
    public final void startForeground(int id, Notification n, int type) { }
    public final void stopForeground(boolean remove) { }
    public final void stopSelf() { }
}
