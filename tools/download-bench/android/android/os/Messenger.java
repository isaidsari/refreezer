package android.os;
public class Messenger {
    private final Handler handler;
    public Messenger(Handler h) { handler = h; }
    public Messenger(IBinder b) { handler = b.handler; }
    public IBinder getBinder() { return new IBinder(handler); }
    public void send(Message m) throws RemoteException { handler.post(() -> handler.handleMessage(m)); }
}
