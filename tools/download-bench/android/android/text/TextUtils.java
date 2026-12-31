package android.text;
public class TextUtils {
    public static String join(CharSequence d, Iterable<?> it) {
        StringBuilder b = new StringBuilder();
        for (Object o : it) { if (b.length() > 0) b.append(d); b.append(o); }
        return b.toString();
    }
}
