package android.net;
public class ConnectivityManager {
    public static volatile boolean online = true;
    public Network getActiveNetwork() { return online ? new Network() : null; }
    public NetworkCapabilities getNetworkCapabilities(Network n) { return new NetworkCapabilities(); }
    public NetworkInfo getActiveNetworkInfo() { return new NetworkInfo(); }
}
