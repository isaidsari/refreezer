package r.r.refreezer;

import java.nio.charset.StandardCharsets;
import java.text.Normalizer;
import java.util.Map;

/**
 * Builds file and folder names of downloads from the user's template ("%artist% - %title%").
 *
 * Only the parts of the path that contain a placeholder are touched, the download folder
 * itself is kept as it is. Each such part is cleaned so it can always be created:
 * - characters not allowed in file names removed (same set as before, existing paths stay the same)
 * - control characters removed, text in NFC, surrounding whitespace trimmed
 * - leading dots removed (would make the file hidden)
 * - at most {@link #MAX_NAME_BYTES} bytes, file systems allow 255 and temporary names add a prefix/suffix
 * - never empty
 *
 * Pure Java (no Android dependencies) so it can be unit tested on the JVM.
 */
public final class PathNames {

    //255 bytes is the limit on ext4/f2fs/FAT, leaves room for ".<id>_" prefix, ".flac", ".id3tmp" etc.
    static final int MAX_NAME_BYTES = 180;

    private PathNames() {
    }

    /** Value inserted into a file name: forbidden and control characters removed, NFC. */
    public static String sanitize(String input) {
        if (input == null) return "";
        String s = Normalizer.normalize(input, Normalizer.Form.NFC);
        StringBuilder out = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c < 0x20 || (c >= 0x7F && c <= 0x9F)) {
                //Tabs/newlines become a space, other control characters are dropped
                if (c == '\t' || c == '\n' || c == '\r') out.append(' ');
                continue;
            }
            if ("\\/?*:%<>|\"".indexOf(c) >= 0) continue;
            out.append(c);
        }
        return out.toString();
    }

    /**
     * Replaces placeholders of the template with already sanitized values and cleans every path
     * part that contained a placeholder. Unknown placeholders are left as they are.
     */
    public static String fill(String template, Map<String, String> values) {
        String[] parts = template.split("/", -1);
        StringBuilder out = new StringBuilder(template.length() + 64);
        for (int i = 0; i < parts.length; i++) {
            String part = parts[i];
            boolean hasPlaceholder = false;
            for (Map.Entry<String, String> e : values.entrySet()) {
                if (part.contains(e.getKey())) {
                    hasPlaceholder = true;
                    part = part.replace(e.getKey(), e.getValue() == null ? "" : e.getValue());
                }
            }
            if (hasPlaceholder) part = cleanName(part);
            if (i > 0) out.append('/');
            out.append(part);
        }
        return out.toString();
    }

    /** One path part: whitespace collapsed and trimmed, no leading dots, length limited, never empty. */
    public static String cleanName(String name) {
        String s = name.replaceAll("\\s+", " ").trim();
        int dots = 0;
        while (dots < s.length() && s.charAt(dots) == '.') dots++;
        s = s.substring(dots).trim();
        s = truncateUtf8(s, MAX_NAME_BYTES).trim();
        if (s.isEmpty()) s = "_";
        return s;
    }

    /** Cuts the string to at most maxBytes UTF-8 bytes, never in the middle of a character. */
    public static String truncateUtf8(String s, int maxBytes) {
        if (s.getBytes(StandardCharsets.UTF_8).length <= maxBytes) return s;
        int bytes = 0;
        int i = 0;
        while (i < s.length()) {
            int cp = s.codePointAt(i);
            int len = new String(Character.toChars(cp)).getBytes(StandardCharsets.UTF_8).length;
            if (bytes + len > maxBytes) break;
            bytes += len;
            i += Character.charCount(cp);
        }
        return s.substring(0, i);
    }

    /** "YYYY" of a Deezer date ("2019-05-03"), null if missing or a placeholder date ("0000-00-00"). */
    public static String year(String date) {
        if (date == null || date.length() < 4) return null;
        String y = date.substring(0, 4);
        if (!y.matches("\\d{4}") || y.equals("0000")) return null;
        return y;
    }

    /** Full date if it looks valid, null otherwise. */
    public static String date(String date) {
        if (year(date) == null) return null;
        return date.matches("\\d{4}-\\d{2}-\\d{2}") && !date.endsWith("-00-00") ? date : year(date);
    }
}
