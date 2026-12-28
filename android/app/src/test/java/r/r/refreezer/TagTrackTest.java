package r.r.refreezer;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.lang.reflect.Constructor;
import java.nio.file.Files;
import java.util.Collections;
import java.util.List;

import r.r.refreezer.models.LyricsNew;

public class TagTrackTest {

    @Rule
    public TemporaryFolder tmp = new TemporaryFolder();

    static DownloadService.DownloadSettings settings() throws Exception {
        JSONArray tags = new JSONArray();
        for (String t : new String[]{"title", "album", "artist", "track", "disc", "albumArtist", "date", "label", "isrc",
                "upc", "trackTotal", "bpm", "lyrics", "genre", "contributors", "art"}) tags.put(t);
        Constructor<?> c = DownloadService.DownloadSettings.class.getDeclaredConstructors()[0];
        c.setAccessible(true);
        return (DownloadService.DownloadSettings) c.newInstance(2, false, true, false, "", true, false, ", ", 1400,
                "en", "US", new DownloadService.SelectedTags(tags));
    }

    static JSONObject track() throws Exception {
        return new JSONObject()
                .put("title", "Gölge Haramileri")
                .put("track_position", 3)
                .put("disk_number", 1)
                .put("isrc", "TR1234567890")
                .put("release_date", "0000-00-00")
                .put("bpm", 0)
                .put("artist", new JSONObject().put("name", "Kült"))
                .put("album", new JSONObject().put("title", "Kötü İnsanları Tanıma Senesi").put("id", 1))
                .put("contributors", new JSONArray()
                        .put(new JSONObject().put("name", "Kült"))
                        .put(new JSONObject().put("name", "Kültür")));
    }

    static JSONObject album() throws Exception {
        return new JSONObject()
                .put("artist", new JSONObject().put("name", "Kült"))
                .put("release_date", "2019-05-03")
                .put("label", "Pasaj")
                .put("upc", "123")
                .put("nb_tracks", 10)
                .put("genres", new JSONObject().put("data", new JSONArray()
                        .put(new JSONObject().put("name", "Rock"))
                        .put(new JSONObject().put("name", "Alternatif"))));
    }

    private File mp3() throws Exception {
        File f = tmp.newFile("t.mp3");
        Files.write(f.toPath(), Id3Validator.silentMpeg(40));
        return f;
    }

    @Test
    public void mp3AllTags() throws Exception {
        File f = mp3();
        String audio = Id3Validator.audioSha256(f);
        JSONObject privateJson = new JSONObject().put("SNG_CONTRIBUTORS", new JSONObject()
                .put("composer", new JSONArray().put("Ahmet"))
                .put("producer", new JSONArray().put("Mehmet")));
        //Only synced lyrics, unsynced text is JSON null
        JSONObject lyricsJson = new JSONObject().put("data", new JSONObject().put("track", new JSONObject()
                .put("lyrics", new JSONObject().put("text", JSONObject.NULL).put("synchronizedLines", new JSONArray()
                        .put(new JSONObject().put("line", "Birinci").put("milliseconds", 1000).put("duration", JSONObject.NULL).put("lrcTimestamp", "[00:01.00]"))
                        .put(new JSONObject().put("line", "İkinci").put("milliseconds", 2000).put("duration", 500).put("lrcTimestamp", "[00:02.00]"))))));
        File cover = tmp.newFile("c.jpg");
        Files.write(cover.toPath(), new byte[]{(byte) 0xFF, (byte) 0xD8, 1, 2, (byte) 0xFF, (byte) 0xD9});

        new Deezer().tagTrack(f.getPath(), track(), album(), cover.getPath(), new LyricsNew(lyricsJson), privateJson, settings());

        Id3v24Writer.Tag tag = Id3v24Writer.read(f);
        assertEquals("Gölge Haramileri", tag.getText("TIT2"));
        assertEquals("Kült, Kültür", tag.getText("TPE1"));
        assertEquals("Kült", tag.getText("TPE2"));
        assertEquals("Kötü İnsanları Tanıma Senesi", tag.getText("TALB"));
        assertEquals("03/10", tag.getText("TRCK"));
        //Track date is a placeholder, album date used
        assertEquals("2019", tag.getText("TDRC"));
        assertEquals("Rock, Alternatif", tag.getText("TCON"));
        assertEquals("Ahmet", tag.getText("TCOM"));
        assertEquals("Mehmet", tag.userText.get("PRODUCER"));
        assertNull(tag.getText("TBPM"));
        String lyrics = tag.lyrics.values().iterator().next().text;
        assertEquals("Birinci\nİkinci", lyrics);
        assertTrue(tag.picture != null && tag.picture.data.length == 6);
        //Raw bytes check by the independent validator, audio untouched
        List<String> errors = Id3Validator.validate(f, Collections.singletonMap("TIT2", "Gölge Haramileri"), audio);
        assertTrue(errors.toString(), errors.isEmpty());
    }

    //Minimal FLAC: STREAMINFO only (no Vorbis comment block yet) + some audio bytes
    private File flac() throws Exception {
        java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
        out.write(new byte[]{'f', 'L', 'a', 'C', (byte) 0x80, 0, 0, 34});
        byte[] info = new byte[34];
        info[0] = 0x10; info[1] = 0x00; info[2] = 0x10; info[3] = 0x00; //block size 4096
        //sample rate 44100 (20 bits), channels 2, bps 16, total samples 44100
        long v = (44100L << 44) | (1L << 41) | (15L << 36) | 44100L;
        for (int i = 0; i < 8; i++) info[10 + i] = (byte) (v >>> (56 - 8 * i));
        out.write(info);
        out.write(new byte[8192]);
        File f = tmp.newFile("t.flac");
        Files.write(f.toPath(), out.toByteArray());
        return f;
    }

    @Test
    public void flacWithoutCommentBlock() throws Exception {
        File f = flac();
        JSONObject privateJson = new JSONObject().put("SNG_CONTRIBUTORS", new JSONObject()
                .put("mixer", new JSONArray().put("Ayşe"))
                .put("producer", new JSONArray().put("Mehmet")));
        File cover = tmp.newFile("c.jpg");
        Files.write(cover.toPath(), new byte[]{(byte) 0xFF, (byte) 0xD8, 1, 2, (byte) 0xFF, (byte) 0xD9});
        new Deezer().tagTrack(f.getPath(), track(), album(), cover.getPath(), null, privateJson, settings());
        org.jaudiotagger.tag.Tag tag = org.jaudiotagger.audio.AudioFileIO.read(f).getTag();
        assertEquals("Gölge Haramileri", tag.getFirst(org.jaudiotagger.tag.FieldKey.TITLE));
        assertEquals("Kült, Kültür", tag.getFirst(org.jaudiotagger.tag.FieldKey.ARTIST));
        assertEquals("Kült", tag.getFirst(org.jaudiotagger.tag.FieldKey.ALBUM_ARTIST));
        assertEquals("2019-05-03", tag.getFirst("DATE"));
        //Producer used to overwrite the mixer
        assertEquals("Ayşe", tag.getFirst(org.jaudiotagger.tag.FieldKey.MIXER));
        assertEquals("Mehmet", tag.getFirst(org.jaudiotagger.tag.FieldKey.PRODUCER));
        assertEquals(1, tag.getArtworkList().size());
        assertTrue(Deezer.hasTitleTag(f));
    }

    @Test
    public void untaggedFilesAreDetected() throws Exception {
        assertTrue(!Deezer.hasTitleTag(mp3()));
        assertTrue(!Deezer.hasTitleTag(flac()));
    }

    @Test
    public void albumUnavailableStillHasAlbumArtist() throws Exception {
        File f = mp3();
        JSONObject noAlbum = new JSONObject().put("error", new JSONObject().put("code", 800));
        new Deezer().tagTrack(f.getPath(), track(), noAlbum, "", null, null, settings());
        Id3v24Writer.Tag tag = Id3v24Writer.read(f);
        assertEquals("Kült", tag.getText("TPE2"));
        assertEquals("03", tag.getText("TRCK"));
        assertNull(tag.getText("TDRC"));
        assertTrue(tag.lyrics.isEmpty());
    }

    @Test
    public void nullLyricsTextIsNotWritten() throws Exception {
        JSONObject lyricsJson = new JSONObject().put("data", new JSONObject().put("track", new JSONObject()
                .put("lyrics", new JSONObject().put("text", JSONObject.NULL).put("writers", JSONObject.NULL))));
        LyricsNew l = new LyricsNew(lyricsJson);
        assertNull(l.getUnsyncedLyrics());
        assertNull(l.getWriters());
        assertNull(Deezer.unsyncedLyrics(l));
    }
}
