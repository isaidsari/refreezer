package android.util;

/** JVM stand-in for android.util.Pair. */
public class Pair<F, S> {
    public final F first;
    public final S second;
    public Pair(F first, S second) {
        this.first = first;
        this.second = second;
    }
}
