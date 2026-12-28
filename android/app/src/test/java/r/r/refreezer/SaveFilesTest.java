package r.r.refreezer;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.nio.file.Files;
import java.util.Random;

public class SaveFilesTest {

    @Rule
    public TemporaryFolder tmp = new TemporaryFolder();

    private File file(String name, byte[] data) throws Exception {
        File f = new File(tmp.getRoot(), name);
        Files.write(f.toPath(), data);
        return f;
    }

    private static byte[] garbage(int size, long seed) {
        byte[] b = new byte[size];
        new Random(seed).nextBytes(b);
        return b;
    }

    @Test
    public void mp3WithAndWithoutTag() throws Exception {
        byte[] audio = Id3Validator.silentMpeg(40);
        assertTrue(SaveFiles.isValidAudio(file("a.mp3", audio), "a.mp3"));
        ByteArrayOutputStream withTag = new ByteArrayOutputStream();
        withTag.write(new byte[]{'I', 'D', '3', 4, 0, 0, 0, 0, 0, 20});
        withTag.write(new byte[20]);
        withTag.write(audio);
        assertTrue(SaveFiles.isValidAudio(file("b.mp3", withTag.toByteArray()), "b.mp3"));
    }

    @Test
    public void garbageIsRejected() throws Exception {
        //Wrong decryption key gives random looking data
        for (long seed = 0; seed < 50; seed++) {
            byte[] data = garbage(200 * 1024, seed);
            assertFalse("seed " + seed, SaveFiles.isValidAudio(file("g" + seed + ".mp3", data), "g.mp3"));
            assertFalse(SaveFiles.isValidAudio(file("g" + seed + ".flac", data), "g.flac"));
        }
        //HTML error page
        assertFalse(SaveFiles.isValidAudio(file("e.mp3", ("<html>" + new String(new char[2000]).replace('\0', 'x')).getBytes()), "e.mp3"));
        //Too short
        assertFalse(SaveFiles.isValidAudio(file("s.mp3", new byte[10]), "s.mp3"));
    }

    @Test
    public void flacNeedsMagic() throws Exception {
        byte[] flac = garbage(4096, 1);
        flac[0] = 'f'; flac[1] = 'L'; flac[2] = 'a'; flac[3] = 'C';
        assertTrue(SaveFiles.isValidAudio(file("a.flac", flac), "a.flac"));
        //MP3 data saved with .flac name (quality mixup) is rejected
        assertFalse(SaveFiles.isValidAudio(file("b.flac", Id3Validator.silentMpeg(40)), "b.flac"));
    }

    @Test
    public void jpegChecks() throws Exception {
        byte[] jpeg = garbage(5000, 2);
        jpeg[0] = (byte) 0xFF; jpeg[1] = (byte) 0xD8;
        jpeg[4998] = (byte) 0xFF; jpeg[4999] = (byte) 0xD9;
        assertTrue(SaveFiles.isJpeg(file("c.jpg", jpeg)));
        //Cut off download
        byte[] cut = java.util.Arrays.copyOf(jpeg, 3000);
        cut[2998] = 0; cut[2999] = 0;
        for (int i = 1000; i < 3000; i++) if ((cut[i] & 0xFF) == 0xFF) cut[i] = 0;
        assertFalse(SaveFiles.isJpeg(file("d.jpg", cut)));
        //Error page / empty file
        assertFalse(SaveFiles.isJpeg(file("e.jpg", "<html>not found</html>".getBytes())));
        assertFalse(SaveFiles.isJpeg(file("f.jpg", new byte[0])));
    }

    @Test
    public void writeAtomicallyReplacesAndLeavesNoTemp() throws Exception {
        File target = file("cover.jpg", new byte[]{1, 2, 3});
        SaveFiles.writeAtomically(target, new byte[]{4, 5});
        assertArrayEquals(new byte[]{4, 5}, SaveFiles.readAll(target));
        String[] names = tmp.getRoot().list();
        assertEquals(1, names.length);
    }
}
