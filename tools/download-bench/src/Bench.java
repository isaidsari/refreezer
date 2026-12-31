package r.r.refreezer;

import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import android.os.*;

import com.squareup.okhttp.*;

import java.io.File;
import java.io.FileInputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.SocketAddress;
import java.net.URL;
import java.nio.file.*;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.TimeUnit;

import javax.net.SocketFactory;
import javax.net.ssl.*;

/**
 * Runs the app's own download service, unchanged, against the fake Deezer and measures it.
 * Settings come as key=value arguments, see README.md. Prints one line per run.
 */
public class Bench {
    static Map<String, String> args = new HashMap<>();

    static String arg(String k, String d) { return args.getOrDefault(k, d); }

    public static void main(String[] a) throws Exception {
        for (String s : a) args.put(s.substring(0, s.indexOf('=')), s.substring(s.indexOf('=') + 1));
        int tracks = Integer.parseInt(arg("tracks", "12"));
        int threads = Integer.parseInt(arg("threads", "2"));
        boolean flac = arg("quality", "mp3").equals("flac");
        double rtt = Double.parseDouble(arg("rtt", "40"));
        double mbit = Double.parseDouble(arg("mbit", "50"));
        String trouble = arg("trouble", "");
        if (args.containsKey("play")) Playback.run(flac, rtt, mbit);

        File root = new File(arg("dir", "/tmp/download-bench"));
        //keep=1 goes on with what an earlier run with halt=<ms> left behind, as if the app had been killed
        if (!args.containsKey("keep")) delete(root);
        root.mkdirs();
        Context.root = root;
        File music = new File(root, "Music");

        byte[] cover = new byte[Integer.parseInt(arg("cover", "350000"))];
        new Random(3).nextBytes(cover);
        cover[0] = (byte) 0xFF; cover[1] = (byte) 0xD8;
        cover[cover.length - 2] = (byte) 0xFF; cover[cover.length - 1] = (byte) 0xD9;
        FakeDeezer deezer = new FakeDeezer(tracks, Integer.parseInt(arg("seconds", "225")), cover);
        deezer.think = Double.parseDouble(arg("think", "1"));
        for (int i = 0; i < tracks; i++) deezer.audio(Integer.toString(1000 + i), flac && !trouble.contains("noflac"));

        Link link = connect(deezer, rtt, mbit);

        //Trouble
        if (trouble.contains("noflac")) deezer.noFlac = true;
        if (trouble.contains("limit")) deezer.limitOnce = true;
        if (trouble.contains("session")) deezer.sessionLife = 5;
        if (trouble.contains("jwt")) deezer.jwtLife = 3;
        if (trouble.contains("nocover")) deezer.coverMissing = true;
        if (trouble.contains("album")) deezer.albumFailures = 3;
        if (trouble.contains("lyrics")) deezer.lyricsFailures = 4;
        if (trouble.contains("cut")) link.cutAfter = 5_000_000;
        if (trouble.contains("gone")) deezer.unavailable = "1003";
        if (trouble.contains("blip")) deezer.mediaBlip = true;
        if (trouble.contains("login")) deezer.loginBlip = true;
        if (trouble.contains("expired")) deezer.addressExpires = true;

        //The downloads as the app writes them to its database
        SQLiteDatabase db = SQLiteOpenHelper.db;
        for (int i = 0; i < tracks; i++) {
            String id = Integer.toString(1000 + i);
            HashMap<String, Object> d = new HashMap<>();
            d.put("path", music.getPath() + "/%albumArtist%/%album%/%0trackNumber%. %artist% - %title%");
            d.put("private", false);
            d.put("trackId", id);
            d.put("streamTrackId", id);
            d.put("md5origin", "0");
            d.put("mediaVersion", "1");
            d.put("title", "t" + id);
            d.put("image", "");
            d.put("quality", flac ? 9 : 3);
            d.put("trackToken", "token-" + id);
            ContentValues row = Download.flutterToSQL(d);
            db.insert("Downloads", null, row);
        }

        //Same messages the app sends
        DownloadService service = new DownloadService();
        long[] firstDone = {0};
        Handler ui = new Handler();
        service.onCreate();
        Intent intent = new Intent();
        intent.messenger = new Messenger(ui);
        Messenger messenger = new Messenger(service.onBind(intent));
        Bundle settings = new Bundle();
        settings.putString("json", "{\"downloadThreads\":" + threads + ",\"overwriteDownload\":false,\"downloadLyrics\":true,\"trackCover\":false,\"arl\":\"a\",\"albumCover\":true,\"nomediaFiles\":false,"
                + "\"artistSeparator\":\", \",\"albumArtResolution\":1400,\"deezerLanguage\":\"tr\",\"deezerCountry\":\"TR\",\"tags\":[\"title\",\"album\",\"artist\",\"track\",\"disc\",\"albumArtist\",\"date\","
                + "\"label\",\"isrc\",\"upc\",\"trackTotal\",\"bpm\",\"lyrics\",\"genre\",\"contributors\",\"art\"]}");
        send(messenger, DownloadService.SERVICE_SETTINGS_UPDATE, settings);
        send(messenger, DownloadService.SERVICE_LOAD_DOWNLOADS, null);
        long start = System.nanoTime();
        send(messenger, DownloadService.SERVICE_START_DOWNLOAD, null);

        if (args.containsKey("halt")) {
            Thread.sleep(Long.parseLong(arg("halt", "")));
            Runtime.getRuntime().halt(0);
        }

        //Pause and go on in the middle, or fast repeated taps
        if (trouble.contains("pause")) {
            for (int i = 0; i < 3; i++) {
                Thread.sleep(1500 + 400 * i);
                send(messenger, DownloadService.SERVICE_STOP_DOWNLOADS, null);
                Thread.sleep(i == 1 ? 30 : 700);
                send(messenger, DownloadService.SERVICE_START_DOWNLOAD, null);
            }
        }

        //The queue is cleared while two tracks are downloading
        if (trouble.contains("clear")) {
            Thread.sleep(2500);
            Bundle state = new Bundle();
            state.putInt("state", 0);
            send(messenger, DownloadService.SERVICE_REMOVE_DOWNLOADS, state);
            Thread.sleep(300);
            tracks = db.query("Downloads", null, null, null, null, null, null).getCount();
            System.out.println("  left in the queue: " + tracks);
        }
        //No connection at all for a while
        if (trouble.contains("offline")) {
            Thread.sleep(3000);
            android.net.ConnectivityManager.online = false;
            link.down(true);
            Thread.sleep(8000);
            link.down(false);
            android.net.ConnectivityManager.online = true;
        }

        int done, failed;
        Map<Integer, Integer> qualities = new TreeMap<>();
        long deadline = System.nanoTime() + 600_000_000_000L;
        while (true) {
            done = failed = 0;
            qualities.clear();
            Cursor c = db.query("Downloads", null, null, null, null, null, null);
            while (c.moveToNext()) {
                if (c.getInt(4) == 3) { done++; qualities.merge(c.getInt(3), 1, Integer::sum); }
                if (c.getInt(4) > 3) failed++;
            }
            if (done > 0 && firstDone[0] == 0) firstDone[0] = System.nanoTime();
            if (done + failed == tracks) break;
            if (System.nanoTime() > deadline) { System.out.println("TIMEOUT"); break; }
            Thread.sleep(5);
        }
        double seconds = (System.nanoTime() - start) / 1e9;
        double mb = link.down.get() / 1e6;
        System.out.printf(Locale.ROOT, "RESULT %s time=%.2f first=%.2f done=%d failed=%d MBps=%.2f linkuse=%.0f%% connections=%d peak5s=%d output=%s%n",
                arg("name", "?"), seconds, firstDone[0] == 0 ? 0 : (firstDone[0] - start) / 1e9, done, failed, mb / seconds, 100 * mb * 8 / mbit / seconds,
                link.opened.get(), deezer.publicPeak(), digest(music));
        Thread.sleep(300);
        List<String> left = new ArrayList<>();
        for (File f : files(new File(root, "cache"))) if (!f.getPath().contains("/covers/")) left.add(f.getName());
        for (File f : files(music)) if (f.getName().startsWith(".")) left.add(f.getName());
        if (!left.isEmpty()) System.out.println("  left behind: " + left);
        System.out.println("  saved in quality " + qualities + ", requests " + deezer.requests + (link.cutAfter > 0 ? " cuts=" + link.cuts : ""));
        if (args.containsKey("list")) for (File f : files(music)) System.out.println("  " + f.length() + " " + music.toPath().relativize(f.toPath()));
        System.exit(0);
    }

    /** Sends the app's requests to the fake Deezer over the emulated connection. */
    static Link connect(FakeDeezer deezer, double rtt, double mbit) throws Exception {
        //The same HTTP code Android has built in, set up the way Android does it
        KeyStore keys = KeyStore.getInstance("PKCS12");
        try (FileInputStream in = new FileInputStream(arg("keystore", "bench.p12"))) { keys.load(in, "benchpass".toCharArray()); }
        KeyManagerFactory kmf = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
        kmf.init(keys, "benchpass".toCharArray());
        TrustManagerFactory tmf = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        tmf.init(keys);
        SSLContext tls = SSLContext.getInstance("TLS");
        tls.init(kmf.getKeyManagers(), tmf.getTrustManagers(), null);
        Link link = new Link(rtt, mbit);
        int https = link.forward(deezer.start(tls)), http = link.forward(deezer.start(null));
        OkHttpClient client = new OkHttpClient();
        client.setConnectionPool(new ConnectionPool(Integer.parseInt(arg("pool", "5")), 5 * 60 * 1000));
        client.setProtocols(Collections.singletonList(Protocol.HTTP_1_1));
        client.setFollowSslRedirects(false);
        client.setConnectTimeout(0, TimeUnit.MILLISECONDS);
        client.setReadTimeout(0, TimeUnit.MILLISECONDS);
        client.setWriteTimeout(0, TimeUnit.MILLISECONDS);
        client.setSslSocketFactory(tls.getSocketFactory());
        client.setProxy(java.net.Proxy.NO_PROXY);
        client.setDns(host -> Collections.singletonList(InetAddress.getByAddress(host, new byte[]{127, 0, 0, 1})));
        client.setSocketFactory(new SocketFactory() {
            @Override public Socket createSocket() {
                return new Socket() {
                    @Override public void connect(SocketAddress to, int timeout) throws java.io.IOException {
                        int port = ((InetSocketAddress) to).getPort() == 443 ? https : http;
                        super.connect(new InetSocketAddress(InetAddress.getLoopbackAddress(), port), timeout);
                        setTcpNoDelay(true);
                    }
                };
            }
            @Override public Socket createSocket(String h, int p) { throw new UnsupportedOperationException(); }
            @Override public Socket createSocket(String h, int p, InetAddress l, int lp) { throw new UnsupportedOperationException(); }
            @Override public Socket createSocket(InetAddress h, int p) { throw new UnsupportedOperationException(); }
            @Override public Socket createSocket(InetAddress h, int p, InetAddress l, int lp) { throw new UnsupportedOperationException(); }
        });
        URL.setURLStreamHandlerFactory(new OkUrlFactory(client));
        return link;
    }

    static void send(Messenger m, int what, Bundle data) throws Exception {
        Message msg = Message.obtain(null, what);
        msg.setData(data);
        m.send(msg);
    }

    static List<File> files(File dir) throws Exception {
        List<File> out = new ArrayList<>();
        if (!dir.exists()) return out;
        try (java.util.stream.Stream<Path> s = Files.walk(dir.toPath())) { s.filter(Files::isRegularFile).sorted().forEach(p -> out.add(p.toFile())); }
        return out;
    }

    /** Names and contents of everything that was saved, two versions must agree on it */
    static String digest(File dir) throws Exception {
        MessageDigest md = MessageDigest.getInstance("SHA-256");
        for (File f : files(dir)) {
            md.update(dir.toPath().relativize(f.toPath()).toString().getBytes("UTF-8"));
            md.update(Files.readAllBytes(f.toPath()));
        }
        StringBuilder b = new StringBuilder();
        for (byte x : md.digest()) b.append(String.format("%02x", x));
        return b.substring(0, 12);
    }

    static void delete(File f) {
        File[] files = f.listFiles();
        if (files != null) for (File c : files) delete(c);
        f.delete();
    }
}
