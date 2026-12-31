package r.r.refreezer;

import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Constructor;
import java.net.InetAddress;
import java.net.Socket;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.function.BooleanSupplier;

/** Plays tracks through the app's own stream server like the player does: a start, then jumps. */
class Playback {
    static boolean wifi = true;

    static void run(boolean flac, double rtt, double mbit) throws Exception {
        FakeDeezer deezer = new FakeDeezer(5, 225, new byte[1000]);
        for (int i = 0; i < 5; i++) for (boolean f : new boolean[]{false, true}) deezer.audio(Integer.toString(1000 + i), f);
        Bench.connect(deezer, rtt, mbit);
        Constructor<?> create = StreamServer.class.getDeclaredConstructors()[0];
        boolean old = create.getParameterCount() == 2;
        StreamServer server = (StreamServer) (old ? create.newInstance("arl", "/tmp")
                : create.newInstance("arl", "/tmp", (BooleanSupplier) () -> wifi));
        server.start();
        Thread.sleep(200);
        String q = flac ? "9" : "3";
        byte[] plain = flac ? deezer.flac : deezer.mp3;
        //Logs in
        get("1004", 0, q, plain);
        List<Double> starts = new ArrayList<>(), jumps = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            String id = Integer.toString(1000 + i);
            starts.add(get(id, 0, q, plain));
            for (int k = 1; k <= 6; k++) jumps.add(get(id, k * 900_001, q, plain));
        }
        System.out.printf(Locale.ROOT, "PLAY %s start=%.0fms jump=%.0fms requests %s%n", Bench.arg("name", "?"), median(starts), median(jumps), deezer.requests);

        //Queue loaded on Wi-Fi with FLAC, MP3 for mobile data. Leaves Wi-Fi in the middle of the first track
        get("1000", 0, "9", deezer.flac);
        wifi = false;
        get("1000", 2_000_003, "9", deezer.flac);
        System.out.println("  rest of the running track: still the same file");
        String next = "?";
        try { get("1001", 0, "9", deezer.mp3); next = "MP3"; } catch (WrongData e) { next = "FLAC"; }
        System.out.println("  next track on mobile data: " + next);
        System.exit(0);
    }

    static class WrongData extends Exception { WrongData(String m) { super(m); } }

    static double median(List<Double> l) { Collections.sort(l); return l.get(l.size() / 2); }

    /** ms until the first 32 KB are there. Checks every byte */
    static double get(String id, int from, String q, byte[] plain) throws Exception {
        long t = System.nanoTime();
        try (Socket s = new Socket(InetAddress.getByName("127.0.0.1"), 36958)) {
            OutputStream out = s.getOutputStream();
            out.write(("GET /?q=" + q + "&mq=3&id=" + id + "&streamTrackId=" + id + "&trackToken=token-" + id + "&mv=1&md5origin=0 HTTP/1.1\r\nHost: localhost\r\nRange: bytes=" + from + "-\r\n\r\n").getBytes());
            InputStream in = s.getInputStream();
            StringBuilder head = new StringBuilder();
            while (head.indexOf("\r\n\r\n") < 0) { int c = in.read(); if (c < 0) throw new Exception("closed: " + head); head.append((char) c); }
            if (!head.toString().startsWith("HTTP/1.1 206")) throw new Exception(head.toString());
            byte[] b = in.readNBytes(32768);
            double ms = (System.nanoTime() - t) / 1e6;
            for (int i = 0; i < b.length; i++) if (b[i] != plain[from + i]) throw new WrongData("at " + (from + i));
            return ms;
        }
    }
}
