package r.r.refreezer.models;

import org.json.JSONArray;
import org.json.JSONObject;

public class LyricsClassic extends Lyrics {
    public LyricsClassic(){};

    public LyricsClassic(JSONObject json) {
        // Parse lyrics data
        if (json != null) {
            this.id = text(json, "LYRICS_ID");
            this.writers = text(json, "LYRICS_WRITERS");
            this.unsyncedLyrics = text(json, "LYRICS_TEXT");
            this.copyright = text(json, "LYRICS_COPYRIGHTS");

            JSONArray syncedJsonArray = json.optJSONArray("LYRICS_SYNC_JSON");
            if (syncedJsonArray != null) {
                for (int i = 0; i < syncedJsonArray.length(); i++) {
                    JSONObject syncedJson = syncedJsonArray.optJSONObject(i);
                    if ( syncedJson != null) {
                        SynchronizedLyric lyric = new SynchronizedLyric(syncedJson);
                        //A line at 0 ms is valid (first line of some songs), only skip lines that didn't parse
                        if (lyric.isValid()) {
                            syncedLyrics.add(lyric);
                        }
                    }
                }
            }
        }
    }
}
