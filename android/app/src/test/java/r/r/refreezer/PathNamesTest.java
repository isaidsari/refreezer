package r.r.refreezer;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Test;

import java.nio.charset.StandardCharsets;

public class PathNamesTest {

    private static JSONObject track(String title, String artist, String[] contributors, String date) throws Exception {
        JSONObject t = new JSONObject();
        t.put("title", title);
        t.put("track_position", 3);
        t.put("disk_number", 1);
        if (date != null) t.put("release_date", date);
        t.put("artist", new JSONObject().put("name", artist));
        t.put("album", new JSONObject().put("title", "Kötü İnsanları Tanıma Senesi").put("id", 1));
        JSONArray c = new JSONArray();
        for (String name : contributors) c.put(new JSONObject().put("name", name));
        t.put("contributors", c);
        return t;
    }

    private static JSONObject album(String artist, String date) throws Exception {
        return new JSONObject().put("artist", new JSONObject().put("name", artist)).put("release_date", date);
    }

    @Test
    public void defaultTemplate() throws Exception {
        String path = Deezer.generateFilename("/storage/emulated/0/Music/%albumArtist%/%album%/%artist% - %title%",
                track("Gölge Haramileri", "Kült", new String[]{"Kült"}, "2019-05-03"), album("Kült", "2019-05-03"), 3);
        assertEquals("/storage/emulated/0/Music/Kült/Kötü İnsanları Tanıma Senesi/Kült - Gölge Haramileri.mp3", path);
    }

    @Test
    public void allPlaceholders() throws Exception {
        String path = Deezer.generateFilename("/m/%0trackNumber% %trackNumber% %artists% (feat. %feats%) %year% %date% %title%",
                track("Song", "Ali", new String[]{"Ali", "Alican", "Ali", "Ayşe"}, "2020-01-31"), album("Ali", "2020-01-31"), 9);
        //"Alican" must not be dropped because it contains "Ali" (old substring check), duplicates once
        assertEquals("/m/03 3 Ali, Alican, Ayşe (feat. Alican, Ayşe) 2020 2020-01-31 Song.flac", path);
    }

    @Test
    public void noFeatsLeavesNoPlaceholder() throws Exception {
        String path = Deezer.generateFilename("/m/%artist% - %title% %feats%",
                track("Song", "Ali", new String[]{"Ali"}, "2020-01-31"), album("Ali", "2020-01-31"), 3);
        assertEquals("/m/Ali - Song.mp3", path);
    }

    @Test
    public void forbiddenAndControlCharacters() throws Exception {
        String path = Deezer.generateFilename("/m/%albumArtist%/%artist% - %title%",
                track("What? / Why: \"Now\"*\tTab$1 \\x", "AC/DC", new String[]{"AC/DC"}, "2020-01-31"), album("AC/DC", null), 3);
        assertEquals("/m/ACDC/ACDC - What Why Now Tab$1 x.mp3", path);
    }

    @Test
    public void leadingDotsAndEmptyNames() throws Exception {
        String path = Deezer.generateFilename("/m/%album%/%title%",
                track("...Ready", "A", new String[]{"A"}, "2020-01-31"), album("A", null), 3);
        assertEquals("/m/Kötü İnsanları Tanıma Senesi/Ready.mp3", path);
        path = Deezer.generateFilename("/m/%title%", track("???", "A", new String[]{"A"}, null), album("A", null), 3);
        assertEquals("/m/_.mp3", path);
    }

    @Test
    public void placeholderDateUsesAlbumDate() throws Exception {
        String path = Deezer.generateFilename("/m/%year% - %title%",
                track("T", "A", new String[]{"A"}, "0000-00-00"), album("A", "1999-12-01"), 3);
        assertEquals("/m/1999 - T.mp3", path);
        path = Deezer.generateFilename("/m/%year% - %title%",
                track("T", "A", new String[]{"A"}, null), new JSONObject().put("error", new JSONObject().put("code", 800)), 3);
        assertEquals("/m/- T.mp3", path);
    }

    @Test
    public void albumArtistFallsBackToTrackArtist() throws Exception {
        String path = Deezer.generateFilename("/m/%albumArtist%/%title%",
                track("T", "Kült", new String[]{"Kült"}, null), new JSONObject().put("error", new JSONObject().put("code", 800)), 3);
        assertEquals("/m/Kült/T.mp3", path);
    }

    @Test
    public void nfdBecomesNfc() throws Exception {
        String nfd = "o\u0308lu\u0308m";
        String path = Deezer.generateFilename("/m/%title%", track(nfd, "A", new String[]{"A"}, null), album("A", null), 3);
        assertEquals("/m/ölüm.mp3", path);
    }

    @Test
    public void longNamesAreCutOnCharacterBoundary() {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < 300; i++) sb.append('ş');
        String name = PathNames.cleanName(sb.toString());
        int bytes = name.getBytes(StandardCharsets.UTF_8).length;
        assertTrue(bytes <= PathNames.MAX_NAME_BYTES);
        assertEquals(PathNames.MAX_NAME_BYTES / 2, name.length());
        //Emoji (surrogate pair) never split
        String emoji = PathNames.truncateUtf8("ab\uD83C\uDFB5", 5);
        assertEquals("ab", emoji);
    }

    @Test
    public void baseFolderIsNotTouched() {
        java.util.LinkedHashMap<String, String> v = new java.util.LinkedHashMap<>();
        v.put("%title%", "T");
        assertEquals("/storage/My  Music ./.x/T", PathNames.fill("/storage/My  Music ./.x/%title%", v));
    }

    @Test
    public void userUploadedGetsExtension() {
        assertEquals("/m/My Song.mp3", Deezer.generateUserUploadedMP3Filename("/m/%artist% %title%", "My Song"));
    }

    @Test
    public void years() {
        assertEquals("2019", PathNames.year("2019-05-03"));
        assertNull(PathNames.year("0000-00-00"));
        assertNull(PathNames.year(null));
        assertNull(PathNames.year("19"));
        assertEquals("2019", PathNames.date("2019-00-00"));
        assertEquals("2019-05-03", PathNames.date("2019-05-03"));
    }
}
