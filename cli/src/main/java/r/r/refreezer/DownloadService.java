package r.r.refreezer;

import org.json.JSONArray;

/**
 * Only the settings classes of the app's DownloadService (an Android Service), which Deezer.tagTrack takes.
 * Same fields as the app. A real CLI would move these into their own file shared by both.
 */
public class DownloadService {

    static class DownloadSettings {
        int downloadThreads = 2;
        boolean overwriteDownload = false;
        boolean downloadLyrics = false;
        boolean trackCover = false;
        String arl;
        boolean albumCover = false;
        boolean nomediaFiles = false;
        String artistSeparator = ", ";
        int albumArtResolution = 1400;
        String deezerLanguage = "en";
        String deezerCountry = "US";
        SelectedTags tags = new SelectedTags(new JSONArray(java.util.List.of(
                "title", "album", "artist", "track", "disc", "albumArtist", "date", "label",
                "isrc", "upc", "trackTotal", "bpm", "lyrics", "genre", "contributors", "art")));
    }

    static class SelectedTags {
        boolean title, album, artist, track, disc, albumArtist, date, label, isrc, upc,
                trackTotal, bpm, lyrics, genre, contributors, albumArt;

        SelectedTags(JSONArray json) {
            for (int i = 0; i < json.length(); i++) {
                switch (json.getString(i)) {
                    case "title": title = true; break;
                    case "album": album = true; break;
                    case "artist": artist = true; break;
                    case "track": track = true; break;
                    case "disc": disc = true; break;
                    case "albumArtist": albumArtist = true; break;
                    case "date": date = true; break;
                    case "label": label = true; break;
                    case "isrc": isrc = true; break;
                    case "upc": upc = true; break;
                    case "trackTotal": trackTotal = true; break;
                    case "bpm": bpm = true; break;
                    case "lyrics": lyrics = true; break;
                    case "genre": genre = true; break;
                    case "contributors": contributors = true; break;
                    case "art": albumArt = true; break;
                }
            }
        }
    }
}
