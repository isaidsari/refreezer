package r.r.refreezer;

import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.locks.LockSupport;

/**
 * The phone's internet connection: every byte between the app and the fake Deezer goes through here.
 * - each direction takes half a round trip, opening a connection takes a full one more (TCP handshake)
 * - all connections share one downlink of the given speed
 * - a connection starts slowly (10 packets per round trip) and doubles, like TCP does
 */
class Link {
    final long rttNanos;
    final double bytesPerNano;
    final AtomicInteger opened = new AtomicInteger();
    final AtomicLong down = new AtomicLong();
    /** Cuts every download connection once after this many bytes, 0 = never */
    volatile long cutAfter = 0;
    final AtomicInteger cuts = new AtomicInteger();
    private long linkFree = System.nanoTime();
    private volatile boolean dead = false;
    private final java.util.Set<Socket> open = java.util.concurrent.ConcurrentHashMap.newKeySet();

    /** No connection: open ones break, new ones are refused */
    void down(boolean down) {
        dead = down;
        if (down) for (Socket s : open) close(s);
    }

    Link(double rttMs, double mbit) {
        rttNanos = (long) (rttMs * 1e6);
        bytesPerNano = mbit * 1e6 / 8 / 1e9;
    }

    /** Listens on a local port and forwards to the server's port. */
    int forward(int serverPort) throws Exception {
        ServerSocket listener = new ServerSocket(0, 200, InetAddress.getLoopbackAddress());
        daemon("link-accept", () -> {
            while (true) {
                Socket client = listener.accept();
                long ready = System.nanoTime() + rttNanos;
                if (dead) { close(client); continue; }
                opened.incrementAndGet();
                open.add(client);
                client.setTcpNoDelay(true);
                Socket server = new Socket(InetAddress.getLoopbackAddress(), serverPort);
                server.setTcpNoDelay(true);
                pump(client, server, ready, false);
                pump(server, client, 0, true);
            }
        });
        return listener.getLocalPort();
    }

    private static final byte[] END = new byte[0];

    private static class Chunk {
        final byte[] data;
        final long at;
        Chunk(byte[] data, long at) { this.data = data; this.at = at; }
    }

    private void pump(Socket from, Socket to, long notBefore, boolean downlink) {
        LinkedBlockingQueue<Chunk> queue = new LinkedBlockingQueue<>();
        daemon("link-in", () -> {
            long roundStart = 0, roundSent = 0, window = 14600, last = 0, total = 0;
            boolean cut = false;
            try {
                InputStream in = from.getInputStream();
                byte[] buffer = new byte[8 * 1024];
                int n;
                while ((n = in.read(buffer)) != -1) {
                    long now = System.nanoTime();
                    long at = Math.max(now, notBefore);
                    if (downlink) {
                        //Slow start, again after a second of silence
                        if (now - last > 1_000_000_000L) { window = 14600; roundStart = now; roundSent = 0; }
                        if (now - roundStart > rttNanos) {
                            if (roundSent >= window) window = Math.min(window * 2, 8 << 20);
                            roundStart = now;
                            roundSent = 0;
                        } else if (roundSent >= window) {
                            sleepUntil(roundStart + rttNanos);
                            window = Math.min(window * 2, 8 << 20);
                            roundStart = System.nanoTime();
                            roundSent = 0;
                        }
                        roundSent += n;
                        synchronized (this) {
                            linkFree = Math.max(System.nanoTime(), linkFree) + (long) (n / bytesPerNano);
                            at = linkFree;
                        }
                        sleepUntil(at);
                        last = System.nanoTime();
                        down.addAndGet(n);
                        total += n;
                        if (cutAfter > 0 && total > cutAfter) {
                            cuts.incrementAndGet();
                            cut = true;
                            break;
                        }
                    }
                    byte[] data = new byte[n];
                    System.arraycopy(buffer, 0, data, 0, n);
                    queue.add(new Chunk(data, at + rttNanos / 2));
                }
            } catch (Exception ignored) {
            }
            queue.add(new Chunk(END, System.nanoTime() + (cut ? 0 : rttNanos / 2)));
        });
        daemon("link-out", () -> {
            try {
                OutputStream out = to.getOutputStream();
                Chunk c;
                while ((c = queue.take()).data != END) {
                    sleepUntil(c.at);
                    out.write(c.data);
                }
                sleepUntil(c.at);
            } catch (Exception ignored) {
            }
            close(to);
            close(from);
            open.remove(downlink ? to : from);
        });
    }

    static void sleepUntil(long nanos) {
        long left;
        while ((left = nanos - System.nanoTime()) > 0) LockSupport.parkNanos(left);
    }

    private static void close(Socket s) {
        try { s.close(); } catch (Exception ignored) { }
    }

    interface Body { void run() throws Exception; }

    static void daemon(String name, Body body) {
        Thread t = new Thread(() -> {
            try { body.run(); } catch (Exception e) { e.printStackTrace(); }
        }, name);
        t.setDaemon(true);
        t.start();
    }
}
