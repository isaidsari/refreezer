package r.r.refreezer.models;

import org.json.JSONException;
import org.json.JSONObject;

public class SynchronizedLyric {
    private long offset; // in milliseconds
    private long duration; // in milliseconds
    private String text;
    private String lrcTimestamp;
    //Line had a time and text
    private boolean valid = false;

    public SynchronizedLyric(JSONObject json) {
        try {
            if (json.has("milliseconds") && json.has("line")) {
                this.offset = json.getLong("milliseconds");
                this.duration = json.optLong("duration", 0);
                this.text = json.isNull("line") ? "" : json.getString("line");
                String timestamp = json.has("lrcTimestamp") && !json.isNull("lrcTimestamp") ? json.optString("lrcTimestamp")
                        : (json.has("lrc_timestamp") && !json.isNull("lrc_timestamp") ? json.optString("lrc_timestamp") : null);
                this.lrcTimestamp = (timestamp == null || timestamp.isEmpty()) ? null : timestamp;
                this.valid = true;
            }
        } catch (JSONException e) {
            // Handle JSON parsing exceptions
            System.err.println("Error parsing SynchronizedLyric JSON: " + e.getMessage());
        }
    }

    // Getters
    public boolean isValid() {
        return valid;
    }

    public long getOffset() {
        return offset;
    }

    public long getDuration() {
        return duration;
    }

    public String getText() {
        return text;
    }

    public String getLrcTimestamp() {
        return lrcTimestamp;
    }
}