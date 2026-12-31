package android.os;
import java.util.concurrent.*;
/** All handlers share one thread, like the main looper. */
public class Handler {
    static final ScheduledExecutorService MAIN = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "main-looper");
        t.setDaemon(true);
        return t;
    });
    public void handleMessage(Message msg) { }
    public final boolean post(Runnable r) { return postDelayed(r, 0); }
    public final boolean postDelayed(Runnable r, long ms) {
        MAIN.schedule(() -> { try { r.run(); } catch (Throwable t) { crash(t); } }, ms, TimeUnit.MILLISECONDS);
        return true;
    }
    static void crash(Throwable t) {
        t.printStackTrace();
        System.out.println("APP CRASH on the main thread: " + t);
        System.exit(3);
    }
}
