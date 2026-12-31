package r.r.refreezer;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

import java.util.ArrayList;
import java.util.Base64;
import java.util.Collections;
import java.util.List;
import java.util.Random;

public class DeezerRequestsTest {

    @Test
    public void readsExpiryOfTheLoginToken() {
        String claims = Base64.getUrlEncoder().withoutPadding().encodeToString("{\"sub\":\"ş?>\",\"exp\":1798723843}".getBytes(java.nio.charset.StandardCharsets.UTF_8));
        assertEquals(1798723843000L, Deezer.jwtExpiry("head." + claims + ".signature"));
        //Without one the token is asked for every time, as before
        assertEquals(0, Deezer.jwtExpiry(""));
        assertEquals(0, Deezer.jwtExpiry("not a token"));
        assertEquals(0, Deezer.jwtExpiry("a.b!.c"));
    }

    @Test
    public void decodesBase64OfAnyLength() {
        Random random = new Random(1);
        for (int length = 0; length < 70; length++) {
            byte[] data = new byte[length];
            random.nextBytes(data);
            assertArrayEquals(data, Deezer.base64(Base64.getEncoder().encodeToString(data)));
            assertArrayEquals(data, Deezer.base64(Base64.getEncoder().withoutPadding().encodeToString(data)));
        }
    }

    @Test
    public void staysBelowTheRequestLimit() throws Exception {
        Deezer.Pace pace = new Deezer.Pace(5, 200);
        List<Long> calls = Collections.synchronizedList(new ArrayList<>());
        List<Thread> threads = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            Thread thread = new Thread(() -> {
                try {
                    for (int j = 0; j < 5; j++) {
                        pace.await();
                        calls.add(System.nanoTime());
                    }
                } catch (InterruptedException ignored) {
                }
            });
            threads.add(thread);
            thread.start();
        }
        for (Thread thread : threads) thread.join();
        assertEquals(20, calls.size());
        Collections.sort(calls);
        for (int i = 5; i < calls.size(); i++)
            assertTrue("six calls in " + (calls.get(i) - calls.get(i - 5)) / 1e6 + " ms", calls.get(i) - calls.get(i - 5) > 185_000_000L);
    }
}
