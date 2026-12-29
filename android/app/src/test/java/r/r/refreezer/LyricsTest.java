package r.r.refreezer;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Arrays;

import r.r.refreezer.models.LyricsClassic;
import r.r.refreezer.models.LyricsNew;

public class LyricsTest {

    @Rule
    public TemporaryFolder tmp = new TemporaryFolder();

    private static final String NFD = "Go\u0308lge s\u0327arkı";

    private static JSONObject track() throws Exception {
        return TagTrackTest.track().put("duration", 245).put("title", NFD);
    }

    private static LyricsNew pipe(JSONArray lines, Object text) throws Exception {
        return new LyricsNew(new JSONObject().put("data", new JSONObject().put("track", new JSONObject()
                .put("lyrics", new JSONObject().put("text", text).put("synchronizedLines", lines)))));
    }

    @Test
    public void lrcFile() throws Exception {
        JSONArray lines = new JSONArray()
                .put(new JSONObject().put("line", "Birinci satır").put("milliseconds", 1500).put("lrcTimestamp", "[00:01.50]"))
                //Missing timestamp is built from milliseconds instead of dropping the line
                .put(new JSONObject().put("line", "İkinci\tsatır").put("milliseconds", 83456).put("lrcTimestamp", JSONObject.NULL))
                .put(new JSONObject().put("line", NFD).put("milliseconds", 90000).put("lrcTimestamp", ""));
        String lrc = Deezer.generateLRC(pipe(lines, "x"), track());
        assertEquals("[ar:Kült, Kültür]\r\n[al:Kötü İnsanları Tanıma Senesi]\r\n[ti:Gölge şarkı]\r\n[length:04:05]\r\n"
                + "[00:01.50]Birinci satır\r\n[01:23.45]İkincisatır\r\n[01:30.00]Gölge şarkı\r\n", lrc);
    }

    @Test
    public void lrcBytesHaveUtf8Bom() {
        byte[] b = SaveFiles.lrcBytes("[ti:Şş]");
        assertArrayEquals(new byte[]{(byte) 0xEF, (byte) 0xBB, (byte) 0xBF}, Arrays.copyOf(b, 3));
        assertEquals("[ti:Şş]", new String(b, 3, b.length - 3, StandardCharsets.UTF_8));
    }

    @Test
    public void classicKeepsLineAtZero() throws Exception {
        LyricsClassic l = new LyricsClassic(new JSONObject().put("LYRICS_TEXT", "a\nb").put("LYRICS_SYNC_JSON", new JSONArray()
                .put(new JSONObject().put("line", "İlk").put("milliseconds", "0").put("lrc_timestamp", "[00:00.00]").put("duration", "100"))
                .put(new JSONObject().put("line", "İkinci").put("milliseconds", "1000").put("lrc_timestamp", "[00:01.00]").put("duration", "100"))
                //Empty entry Deezer sometimes sends
                .put(new JSONObject())));
        assertEquals(2, l.getSyncedLyrics().size());
        assertEquals("İlk", l.getSyncedLyrics().get(0).getText());
    }

    @Test
    public void mp3LyricsAreUtf8Nfc() throws Exception {
        File f = tmp.newFile("l.mp3");
        Files.write(f.toPath(), Id3Validator.silentMpeg(40));
        new Deezer().tagTrack(f.getPath(), track(), TagTrackTest.album(), "", pipe(new JSONArray(), NFD + "\r\nİkinci"), null, TagTrackTest.settings());
        Id3v24Writer.Tag tag = Id3v24Writer.read(f);
        assertEquals("Gölge şarkı\nİkinci", tag.lyrics.values().iterator().next().text);
        //USLT frame: encoding byte 0x03 (UTF-8)
        boolean found = false;
        for (Id3Validator.Frame frame : Id3Validator.frames(Files.readAllBytes(f.toPath()))) {
            if (frame.id.equals("USLT")) {
                found = true;
                assertEquals(3, frame.data[0]);
            }
        }
        assertTrue(found);
    }
}
