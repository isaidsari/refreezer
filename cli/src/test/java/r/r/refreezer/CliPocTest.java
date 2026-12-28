package r.r.refreezer;

import org.jaudiotagger.audio.AudioFileIO;
import org.jaudiotagger.tag.FieldKey;
import org.jaudiotagger.tag.Tag;
import org.json.JSONObject;
import org.junit.Assume;
import org.junit.Test;

import javax.crypto.Cipher;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.io.File;
import java.nio.file.Files;
import java.util.Arrays;
import java.util.Random;

import static org.junit.Assert.*;

/** Offline checks that the app's decrypt and tag code works unchanged on a plain JVM. */
public class CliPocTest {

    @Test
    public void decryptsStripedBlowfishFile() throws Exception {
        byte[] plain = new byte[2048 * 7 + 100];
        new Random(1).nextBytes(plain);
        //Encrypt like the CDN does: every 3rd full 2048 byte chunk, Blowfish CBC, fixed IV
        byte[] enc = plain.clone();
        Cipher c = Cipher.getInstance("Blowfish/CBC/NoPadding");
        c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(DeezerDecryptor.getKey("3135556"), "Blowfish"),
                new IvParameterSpec(new byte[]{0, 1, 2, 3, 4, 5, 6, 7}));
        for (int i = 0; (i + 1) * 2048 <= enc.length; i++) {
            if (i % 3 != 0) continue;
            byte[] chunk = c.doFinal(Arrays.copyOfRange(enc, i * 2048, (i + 1) * 2048));
            System.arraycopy(chunk, 0, enc, i * 2048, 2048);
        }
        File in = File.createTempFile("enc", ".bin");
        File out = File.createTempFile("dec", ".bin");
        Files.write(in.toPath(), enc);
        new DeezerDecryptor("3135556").decryptFile(in.getPath(), out.getPath());
        assertArrayEquals(plain, Files.readAllBytes(out.toPath()));
    }

    static final String TRACK = "{\"id\":3135556,\"title\":\"Şarkı – Test\",\"isrc\":\"TRTEST000001\",\"track_position\":3,"
            + "\"disk_number\":1,\"release_date\":\"2005-02-14\",\"bpm\":120.5,\"md5_image\":\"x\","
            + "\"artist\":{\"name\":\"Göksel\"},\"album\":{\"id\":1,\"title\":\"Ağustos Böceği\"},"
            + "\"contributors\":[{\"name\":\"Göksel\",\"role\":\"Main\"},{\"name\":\"Ümit\",\"role\":\"Featured\"}]}";
    static final String ALBUM = "{\"id\":1,\"title\":\"Ağustos Böceği\",\"label\":\"Plak\",\"upc\":\"0000000000001\","
            + "\"nb_tracks\":12,\"artist\":{\"name\":\"Göksel\"},\"genres\":{\"data\":[{\"name\":\"Pop\"}]}}";

    @Test
    public void tagsMp3AndFlac() throws Exception {
        Assume.assumeTrue("needs ffmpeg", new ProcessBuilder("ffmpeg", "-version").start().waitFor() == 0);
        for (String ext : new String[]{"mp3", "flac"}) {
            File f = File.createTempFile("poc", "." + ext);
            f.delete();
            Process p = new ProcessBuilder("ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i",
                    "sine=frequency=440:duration=1", f.getPath()).inheritIO().start();
            assertEquals(0, p.waitFor());

            Deezer deezer = new Deezer();
            deezer.init(new DownloadLog(), null);
            deezer.tagTrack(f.getPath(), new JSONObject(TRACK), new JSONObject(ALBUM), "", null, null,
                    new DownloadService.DownloadSettings());

            Tag tag = AudioFileIO.read(f).getTag();
            assertEquals(ext, "Şarkı – Test", tag.getFirst(FieldKey.TITLE));
            assertEquals(ext, "Ağustos Böceği", tag.getFirst(FieldKey.ALBUM));
            assertTrue(ext + ": " + tag.getFirst(FieldKey.ARTIST), tag.getFirst(FieldKey.ARTIST).startsWith("Göksel"));
            assertEquals(ext, "TRTEST000001", tag.getFirst(FieldKey.ISRC));
        }
    }

    @Test
    public void buildsFilenameLikeTheApp() throws Exception {
        String name = Deezer.generateFilename("/music/%albumArtist%/%album%/%0trackNumber% - %title%",
                new JSONObject(TRACK), new JSONObject(ALBUM), 9);
        assertEquals("/music/Göksel/Ağustos Böceği/03 - Şarkı – Test.flac", name);
    }
}
