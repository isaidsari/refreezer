package r.r.refreezer;

import java.io.*;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import javax.crypto.Cipher;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import javax.net.ssl.SSLContext;

/**
 * Made-up Deezer with made-up albums and generated audio, answers the requests a download makes.
 * Keeps connections open like the real one, and thinks for a while before each answer.
 */
class FakeDeezer {
    static final int PER_ALBUM = 12;
    final int tracks;
    final int seconds;
    final byte[] cover;
    final byte[] mp3, flac;
    /** ms the server needs for an answer */
    double think = 1;

    final Map<String, AtomicInteger> requests = new ConcurrentSkipListMap<>();
    final List<Long> publicCalls = Collections.synchronizedList(new ArrayList<>());

    //Trouble to stir up
    volatile boolean noFlac = false;
    volatile boolean limitOnce = false;
    volatile int sessionLife = Integer.MAX_VALUE;
    volatile int jwtLife = 360;
    volatile boolean coverMissing = false;
    volatile int albumFailures = 0;
    volatile int lyricsFailures = 0;
    volatile String unavailable = null;
    /** Answers "502" the first time each of these is asked: media, www, audio 403 */
    volatile boolean mediaBlip = false, loginBlip = false, addressExpires = false;

    private final AtomicInteger sessions = new AtomicInteger();
    //Session id -> its API token and the calls made with it
    private final Map<String, String> tokens = new HashMap<>();
    private final Map<String, Integer> tokenCalls = new HashMap<>();
    private final Set<String> limited = ConcurrentHashMap.newKeySet();
    private final Map<String, byte[]> encrypted = new ConcurrentHashMap<>();

    FakeDeezer(int tracks, int seconds, byte[] cover) {
        this.tracks = tracks;
        this.seconds = seconds;
        this.cover = cover;
        mp3 = makeMp3(seconds);
        flac = makeFlac(seconds);
    }

    //320 kbps frames with random content
    static byte[] makeMp3(int seconds) {
        int frames = seconds * 1000 / 26;
        byte[] out = new byte[frames * 1044];
        new Random(1).nextBytes(out);
        for (int i = 0; i < frames; i++) {
            int o = i * 1044;
            out[o] = (byte) 0xFF; out[o + 1] = (byte) 0xFB; out[o + 2] = (byte) 0xE0; out[o + 3] = 0;
        }
        return out;
    }

    //About 900 kbps, STREAMINFO and then random content
    static byte[] makeFlac(int seconds) {
        byte[] out = new byte[seconds * 900 * 1000 / 8];
        new Random(2).nextBytes(out);
        byte[] head = {'f', 'L', 'a', 'C', (byte) 0x80, 0, 0, 34, 0x10, 0, 0x10, 0, 0, 0, 14, 0, 0x30, 0,
                0x0A, (byte) 0xC4, 0x42, (byte) 0xF0, 0, (byte) 0x97, (byte) 0x9B, 0x38};
        System.arraycopy(head, 0, out, 0, head.length);
        out[42] = (byte) 0xFF; out[43] = (byte) 0xF8;
        return out;
    }

    byte[] audio(String id, boolean isFlac) throws Exception {
        String k = id + isFlac;
        byte[] cached = encrypted.get(k);
        if (cached != null) return cached;
        byte[] out = (isFlac ? flac : mp3).clone();
        Cipher c = Cipher.getInstance("Blowfish/CBC/NoPadding");
        c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(DeezerDecryptor.getKey(id), "Blowfish"), new IvParameterSpec(new byte[]{0, 1, 2, 3, 4, 5, 6, 7}));
        for (int o = 0; o + 2048 <= out.length; o += 6144) c.doFinal(out, o, 2048, out, o);
        encrypted.put(k, out);
        return out;
    }

    int start(SSLContext tls) throws Exception {
        ServerSocket socket = tls == null
                ? new ServerSocket(0, 200, InetAddress.getLoopbackAddress())
                : tls.getServerSocketFactory().createServerSocket(0, 200, InetAddress.getLoopbackAddress());
        Link.daemon("deezer-accept", () -> {
            while (true) {
                Socket s = socket.accept();
                s.setTcpNoDelay(true);
                Thread t = new Thread(() -> {
                    try { serve(s); } catch (Exception ignored) { } finally { try { s.close(); } catch (Exception ignored) { } }
                }, "deezer");
                t.setDaemon(true);
                t.start();
            }
        });
        return socket.getLocalPort();
    }

    private void serve(Socket s) throws Exception {
        BufferedInputStream in = new BufferedInputStream(s.getInputStream());
        OutputStream out = s.getOutputStream();
        String line;
        while ((line = readLine(in)) != null) {
            String[] first = line.split(" ");
            Map<String, String> headers = new TreeMap<>(String.CASE_INSENSITIVE_ORDER);
            while (!(line = readLine(in)).isEmpty()) {
                int c = line.indexOf(':');
                headers.put(line.substring(0, c), line.substring(c + 1).trim());
            }
            byte[] body = new byte[0];
            if (headers.containsKey("Content-Length")) body = in.readNBytes(Integer.parseInt(headers.get("Content-Length")));
            else if ("chunked".equalsIgnoreCase(headers.get("Transfer-Encoding"))) body = readChunked(in);
            answer(out, first[0], first[1], headers, new String(body, StandardCharsets.UTF_8));
        }
    }

    private static byte[] readChunked(InputStream in) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        int n;
        while ((n = Integer.parseInt(readLine(in).trim(), 16)) > 0) { b.write(in.readNBytes(n)); readLine(in); }
        readLine(in);
        return b.toByteArray();
    }

    private static String readLine(InputStream in) throws IOException {
        StringBuilder b = new StringBuilder();
        int c;
        while ((c = in.read()) != '\n') {
            if (c == -1) return null;
            if (c != '\r') b.append((char) c);
        }
        return b.toString();
    }

    private void count(String what) { requests.computeIfAbsent(what, k -> new AtomicInteger()).incrementAndGet(); }

    private void think(int ms) throws InterruptedException { Thread.sleep((long) (ms * think)); }

    private void answer(OutputStream out, String method, String path, Map<String, String> headers, String body) throws Exception {
        String host = headers.get("Host");
        if (host.equals("api.deezer.com")) {
            count("public " + path.split("/")[1]);
            publicCalls.add(System.nanoTime());
            think(60);
            String id = path.substring(path.lastIndexOf('/') + 1);
            if (limitOnce && limited.add(path)) { json(out, "{\"error\":{\"type\":\"Exception\",\"message\":\"Quota limit exceeded\",\"code\":4}}"); return; }
            if (path.startsWith("/album/")) {
                synchronized (this) {
                    if (albumFailures > 0) { albumFailures--; json(out, "{\"error\":{\"type\":\"Exception\",\"message\":\"busy\",\"code\":700}}"); return; }
                }
                json(out, album(id));
            } else json(out, track(id));
        } else if (host.equals("auth.deezer.com")) {
            count("jwt");
            think(80);
            long exp = System.currentTimeMillis() / 1000 + jwtLife;
            String claims = Base64.getUrlEncoder().withoutPadding().encodeToString(("{\"exp\":" + exp + "}").getBytes());
            json(out, "{\"jwt\":\"e30." + claims + ".sig" + exp + "\",\"refresh_token\":\"\"}");
        } else if (host.equals("pipe.deezer.com")) {
            count("lyrics");
            think(90);
            String jwt = headers.getOrDefault("Authorization", "").replaceAll(".*\\.sig", "");
            synchronized (this) {
                if (lyricsFailures > 0) { lyricsFailures--; json(out, "{\"errors\":[{\"message\":\"busy\",\"type\":\"InternalError\"}]}"); return; }
            }
            if (!jwt.matches("\\d+") || Long.parseLong(jwt) < System.currentTimeMillis() / 1000) {
                json(out, "{\"errors\":[{\"message\":\"JWT expired\",\"type\":\"JwtTokenExpiredError\"}]}");
                return;
            }
            json(out, lyrics(match(body, "\"trackId\":\"(\\d+)\"")));
        } else if (host.equals("media.deezer.com")) {
            count("stream address");
            think(80);
            if (mediaBlip && limited.add(match(body, "\"token-(\\d+)\""))) { send(out, "502 Bad Gateway", "text/plain", new byte[0], ""); return; }
            boolean isFlac = body.contains("\"FLAC\"");
            String id = match(body, "\"token-(\\d+)\"");
            if ((isFlac && noFlac) || id.equals(unavailable)) { json(out, "{\"data\":[{\"errors\":[{\"code\":2002,\"message\":\"Track token has no sufficient rights on requested media\"}]}]}"); return; }
            json(out, "{\"data\":[{\"media\":[{\"media_type\":\"FULL\",\"cipher\":{\"type\":\"BF_CBC_STRIPE\"},\"format\":\"" + (isFlac ? "FLAC" : "MP3_320")
                    + "\",\"sources\":[{\"url\":\"https://cdnt-stream.dzcdn.net/" + (isFlac ? "flac" : "mp3") + "/" + id + "\",\"provider\":\"ak\"}]}]}]}");
        } else if (host.equals("www.deezer.com")) {
            String call = match(path, "method=([\\w.]+)"), token = match(path, "api_token=(\\w+)");
            count("private " + call);
            think(120);
            if (loginBlip && call.equals("deezer.getUserData") && requests.get("private " + call).get() <= 3) { send(out, "502 Bad Gateway", "text/plain", new byte[0], ""); return; }
            String sid = match(headers.getOrDefault("Cookie", ""), "sid=(\\w+)");
            if (call.equals("deezer.getUserData")) {
                String now;
                synchronized (this) {
                    if (!tokens.containsKey(sid)) sid = "sid" + sessions.incrementAndGet();
                    now = tokens.get(sid);
                    if (now == null) tokens.put(sid, now = "check" + sessions.incrementAndGet());
                }
                json(out, "{\"error\":[],\"results\":{\"USER\":{\"USER_ID\":1,\"OPTIONS\":{\"license_token\":\"lic\"}},\"SESSION_ID\":\"" + sid + "\",\"checkForm\":\"" + now + "\",\"pad\":\"" + pad(6000) + "\"}}");
                return;
            }
            boolean ok;
            synchronized (this) {
                ok = token.equals(tokens.get(sid));
                if (ok && tokenCalls.merge(token, 1, Integer::sum) > sessionLife) { tokens.remove(sid); ok = false; }
            }
            if (!ok) { count("private refused"); json(out, "{\"error\":{\"VALID_TOKEN_REQUIRED\":\"Invalid CSRF token\"},\"results\":{}}"); return; }
            json(out, page(match(body, "(\\d+)")));
        } else if (host.contains("images")) {
            count("cover");
            think(20);
            if (coverMissing) { send(out, "404 Not Found", "text/plain", new byte[0], ""); return; }
            send(out, "200 OK", "image/jpeg", cover, "");
        } else {
            boolean isFlac = path.startsWith("/flac/");
            count((method.equals("HEAD") ? "audio check" : "audio"));
            think(30);
            if (addressExpires && method.equals("GET") && limited.add(path)) { send(out, "403 Forbidden", "text/plain", new byte[0], ""); return; }
            byte[] data = audio(path.substring(path.lastIndexOf('/') + 1), isFlac);
            int from = 0;
            String range = headers.get("Range");
            if (range != null) from = Integer.parseInt(match(range, "bytes=(\\d+)-"));
            String extra = "ETag: \"x\"\r\nAccept-Ranges: bytes\r\n" + (range == null ? "" : "Content-Range: bytes " + from + "-" + (data.length - 1) + "/" + data.length + "\r\n");
            out.write(("HTTP/1.1 " + (range == null ? "200 OK" : "206 Partial Content") + "\r\nContent-Type: audio/mpeg\r\nContent-Length: " + (data.length - from) + "\r\n" + extra + "\r\n").getBytes());
            if (!method.equals("HEAD")) out.write(data, from, data.length - from);
            out.flush();
        }
    }

    static String match(String s, String re) {
        Matcher m = Pattern.compile(re).matcher(s);
        return m.find() ? m.group(1) : "";
    }

    private static void json(OutputStream out, String s) throws IOException {
        send(out, "200 OK", "application/json; charset=utf-8", s.getBytes(StandardCharsets.UTF_8), "");
    }

    private static void send(OutputStream out, String status, String type, byte[] body, String extra) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        b.write(("HTTP/1.1 " + status + "\r\nContent-Type: " + type + "\r\nContent-Length: " + body.length + "\r\n" + extra + "\r\n").getBytes());
        b.write(body);
        out.write(b.toByteArray());
        out.flush();
    }

    static String pad(int n) { char[] c = new char[n]; Arrays.fill(c, 'x'); return new String(c); }

    static int albumOf(int id) { return 9000 + (id - 1000) / PER_ALBUM; }

    static String md5(int album) { return String.format("%032x", album); }

    String track(String sid) {
        int id = Integer.parseInt(sid), album = albumOf(id), n = (id - 1000) % PER_ALBUM + 1;
        return "{\"id\":" + id + ",\"title\":\"Şarkı " + id + " İçin Uydurma Ad\",\"isrc\":\"TR" + id + "\",\"duration\":" + seconds
                + ",\"track_position\":" + n + ",\"disk_number\":1,\"release_date\":\"2020-05-0" + (album % 9 + 1) + "\",\"bpm\":120.4,\"md5_image\":\"" + md5(album)
                + "\",\"contributors\":[{\"id\":1,\"name\":\"Uydurma Sanatçı\"},{\"id\":2,\"name\":\"Konuk Ğüşöç\"}],\"artist\":{\"id\":1,\"name\":\"Uydurma Sanatçı\"},\"album\":{\"id\":"
                + album + ",\"title\":\"Uydurma Albüm " + album + "\",\"md5_image\":\"" + md5(album) + "\"},\"available_countries\":\"" + pad(1200) + "\"}";
    }

    String album(String sid) {
        int id = Integer.parseInt(sid);
        StringBuilder t = new StringBuilder();
        for (int i = 0; i < PER_ALBUM; i++) t.append(i == 0 ? "" : ",").append("{\"id\":").append(i).append(",\"title\":\"t\",\"pad\":\"").append(pad(1100)).append("\"}");
        return "{\"id\":" + id + ",\"title\":\"Uydurma Albüm " + id + "\",\"upc\":\"123" + id + "\",\"label\":\"Uydurma Plak\",\"nb_tracks\":" + PER_ALBUM + ",\"release_date\":\"2020-01-01\",\"md5_image\":\"" + md5(id)
                + "\",\"genres\":{\"data\":[{\"id\":1,\"name\":\"Pop\"},{\"id\":2,\"name\":\"Rock\"}]},\"artist\":{\"id\":1,\"name\":\"Uydurma Sanatçı\"},\"tracks\":{\"data\":[" + t + "]}}";
    }

    String lyrics(String id) {
        //Every fifth track has none
        if (Integer.parseInt(id) % 5 == 0) return "{\"data\":{\"track\":{\"id\":\"" + id + "\",\"lyrics\":null}}}";
        StringBuilder lines = new StringBuilder(), text = new StringBuilder();
        for (int i = 0; i < 40; i++) {
            String l = "uydurma söz satırı " + i + " şarkı " + id;
            lines.append(i == 0 ? "" : ",").append(String.format("{\"lrcTimestamp\":\"[%02d:%02d.00]\",\"line\":\"%s\",\"milliseconds\":%d,\"duration\":4000}", i * 5 / 60, i * 5 % 60, l, i * 5000));
            text.append(l).append("\\n");
        }
        return "{\"data\":{\"track\":{\"id\":\"" + id + "\",\"isExplicit\":false,\"lyrics\":{\"id\":\"1\",\"copyright\":\"c\",\"text\":\"" + text + "\",\"writers\":\"w\",\"synchronizedLines\":[" + lines + "]}}}}";
    }

    String page(String id) {
        return "{\"error\":[],\"results\":{\"DATA\":{\"SNG_ID\":\"" + id + "\",\"TRACK_TOKEN\":\"token-" + id + "\",\"MD5_ORIGIN\":\"0\",\"MEDIA_VERSION\":\"1\",\"SNG_CONTRIBUTORS\":{\"composer\":[\"Besteci Ş\"],\"producer\":[\"Yapımcı " + id
                + "\"],\"mixer\":[\"Mikser\"]},\"pad\":\"" + pad(5000) + "\"}}}";
    }

    /** Most public API calls in any five seconds, Deezer allows 50 */
    int publicPeak() {
        List<Long> all = new ArrayList<>(publicCalls);
        Collections.sort(all);
        int best = 0;
        for (int i = 0, j = 0; i < all.size(); i++) {
            while (all.get(i) - all.get(j) > 5_000_000_000L) j++;
            best = Math.max(best, i - j + 1);
        }
        return best;
    }
}
