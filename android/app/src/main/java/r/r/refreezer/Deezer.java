package r.r.refreezer;

import android.util.Log;
import android.util.Pair;

import org.jaudiotagger.audio.AudioFile;
import org.jaudiotagger.audio.AudioFileIO;
import org.jaudiotagger.tag.FieldKey;
import org.jaudiotagger.tag.Tag;
import org.jaudiotagger.tag.TagOptionSingleton;
import org.jaudiotagger.tag.flac.FlacTag;
import org.jaudiotagger.tag.id3.valuepair.ImageFormats;
import org.jaudiotagger.tag.reference.PictureTypes;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;

import javax.crypto.Cipher;
import javax.crypto.spec.SecretKeySpec;
import javax.net.ssl.HttpsURLConnection;

import r.r.refreezer.models.Lyrics;
import r.r.refreezer.models.LyricsNew;
import r.r.refreezer.models.SynchronizedLyric;

public class Deezer {

    static String USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/79.0.3945.130 Safari/537.36";
    DownloadLog logger;
    volatile String token;
    volatile String arl;
    volatile String sid;
    volatile String licenseToken;
    String contentLanguage = "en";
    volatile boolean authorized = false;
    volatile boolean authorizing = false;

    Deezer() {}

    //Initialize for logging
    void init(DownloadLog logger, String arl) {
        //Load native
        //System.loadLibrary("decryptor-jni");

        this.logger = logger;
        this.arl = arl;
    }

    // Method for when using c libraries for decryption
    //public native void decryptFile(String trackId, String inputFilename, String outputFilename);

    //Authorize GWLight API
    public synchronized void authorize() {
        if (!authorized || sid == null || token == null || token.equals("null")) {
            authorizing = true;
            try {
                //Fresh session
                token = null;
                sid = null;
                callGWAPI("deezer.getUserData", "{}");
                authorized = token != null && !token.equals("null");
            } catch (Exception e) {
                //Retried on next authorize() call (e.g. network was down)
                token = null;
                authorized = false;
                logger.warn("Error authorizing to Deezer API! " + e);
            }
        }
        authorizing = false;
    }

    //Force new session on next authorize(), e.g. after the API token expired
    public synchronized void invalidateSession() {
        authorized = false;
        token = null;
        sid = null;
    }

    //New session after a request with expiredToken was refused. Several downloads notice an expired
    //token at the same time, only the first one may throw it away
    private synchronized void renewSession(String expiredToken) {
        if (expiredToken == null || expiredToken.equals(token)) invalidateSession();
        authorize();
    }

    //Token and session id only work together, both are read at once
    private synchronized String[] session() {
        return new String[]{token, sid};
    }

    private String cookie(String sid) {
        return "arl=" + arl + (sid == null ? "" : "; sid=" + sid);
    }

    //Make POST request
    private String POST(String _url, String data,  Map<String, String> additionalHeaders) {
        try {
            URL url = new URL(_url);
            HttpsURLConnection connection = (HttpsURLConnection) url.openConnection();
            connection.setConnectTimeout(20000);
            connection.setReadTimeout(20000);
            connection.setDoOutput(true);
            connection.setRequestMethod("POST");
            connection.setRequestProperty("User-Agent", USER_AGENT);
            connection.setRequestProperty("Accept-Language", contentLanguage + ",*");
            connection.setRequestProperty("Content-Type", "application/json");
            connection.setRequestProperty("Accept", "*/*");

            // Add additional headers if provided
            if (additionalHeaders != null && !additionalHeaders.isEmpty()) {
                for (Map.Entry<String, String> entry : additionalHeaders.entrySet()) {
                    connection.setRequestProperty(entry.getKey(), entry.getValue());
                }
            }

            //Write body
            if (data != null) {
                try (OutputStream out = connection.getOutputStream()) {
                    out.write(data.getBytes(StandardCharsets.UTF_8));
                }
            }

            //Get response
            return readText(connection);
        } catch (Exception e) {
            e.printStackTrace();
            logger.error("Error posting Deezer request: " + e);
            return null;
        }
    }

    //Whole response as text, IOException if it breaks off in the middle
    private static String readText(HttpURLConnection connection) throws IOException {
        try (InputStream in = connection.getInputStream()) {
            ByteArrayOutputStream out = new ByteArrayOutputStream(16 * 1024);
            byte[] buffer = new byte[16 * 1024];
            int read;
            while ((read = in.read(buffer)) != -1) out.write(buffer, 0, read);
            return out.toString("UTF-8");
        }
    }

    public JSONObject callGWAPI(String method, String body) throws Exception {
        boolean login = method.equals("deezer.getUserData");
        //Get token
        if (!login && token == null) authorize();

        String[] session = session();
        JSONObject out = postGWAPI(method, body, session);

        //API token expired (long running downloads), get a new session and retry once
        JSONObject error = out.optJSONObject("error");
        if (error != null && error.has("VALID_TOKEN_REQUIRED") && !login) {
            logger.warn("Deezer API token expired, refreshing session");
            renewSession(session[0]);
            out = postGWAPI(method, body, session());
        }

        //Save token
        if (login) {
            synchronized (this) {
                if (token == null || token.equals("null")) {
                    token = out.getJSONObject("results").getString("checkForm");
                    sid = out.getJSONObject("results").getString("SESSION_ID");

                    // Get User license code
                    try {
                        JSONObject userData = out.getJSONObject("results").getJSONObject("USER");
                        licenseToken = userData.getJSONObject("OPTIONS").getString("license_token");
                    } catch (JSONException e) {
                        e.printStackTrace();
                        logger.warn("Error getting user License Token - FLAC not available! " + e);
                    }
                }
            }
        }

        return out;
    }

    private JSONObject postGWAPI(String method, String body, String[] session) throws Exception {
        Map<String, String> cookies = new HashMap<>();
        cookies.put("Cookie", cookie(session[1]));
        String data = POST(
                "https://www.deezer.com/ajax/gw-light.php?method=" + method + "&input=3&api_version=1.0&api_token=" + session[0],
                body,
                cookies
        );
        if (data == null)
            throw new IOException("No response from Deezer (" + method + ")");
        return new JSONObject(data);
    }

    //api.deezer.com/$method/$param
    public JSONObject callPublicAPI(String method, String param) throws Exception {
        //Public API is rate limited (50 requests / 5s), returns error code 4 when exceeded
        for (int attempt = 1; ; attempt++) {
            publicApiPace.await();
            JSONObject result = callPublicAPIOnce(method, param);
            JSONObject error = result.optJSONObject("error");
            if (error == null || error.optInt("code") != 4 || attempt >= 5) return result;
            Thread.sleep(1500L * attempt);
        }
    }

    //Stays below Deezer's limit instead of running into it, some room is left for the app's own screens
    final Pace publicApiPace = new Pace(40, 5000);

    //At most count calls in any window of time
    static class Pace {
        private final long[] last;
        private final long window;
        private int next = 0;

        Pace(int count, long windowMs) {
            last = new long[count];
            window = windowMs * 1_000_000L;
            java.util.Arrays.fill(last, System.nanoTime() - window);
        }

        void await() throws InterruptedException {
            long at;
            synchronized (this) {
                at = Math.max(System.nanoTime(), last[next] + window);
                last[next] = at;
                next = (next + 1) % last.length;
            }
            long wait = (at - System.nanoTime()) / 1_000_000L;
            if (wait > 0) Thread.sleep(wait);
        }
    }

    private JSONObject callPublicAPIOnce(String method, String param) throws Exception {
        URL url = new URL("https://api.deezer.com/" + method + "/" + param);
        HttpsURLConnection connection = (HttpsURLConnection)url.openConnection();
        connection.setRequestMethod("GET");
        connection.setRequestProperty("Accept-Language", contentLanguage + ",*");
        connection.setConnectTimeout(20000);
        connection.setReadTimeout(20000);
        return new JSONObject(readText(connection));
    }

    // Method to call the Pipe API
    public JSONObject callPipeApi(Map<String, Object> params) throws Exception {
        for (int attempt = 1; ; attempt++) {
            String jwtToken;
            try {
                jwtToken = getJsonWebToken();
            } catch (Exception e) {
                logger.error("Error getting JsonWebToken: " + e);
                throw e;
            }

            // Headers
            Map<String, String> headers = new HashMap<>();
            headers.put("Cookie", cookie(session()[1]));
            headers.put("Authorization", "Bearer " + jwtToken);

            // Convert params to JSON string
            String paramsJsonString = null;
            if (params != null && !params.isEmpty()) {
                JSONObject paramsJsonObject = new JSONObject(params);
                paramsJsonString = paramsJsonObject.toString();
            }

            String response = POST("https://pipe.deezer.com/api/", paramsJsonString, headers);
            if (response == null) throw new IOException("No response from Deezer (pipe)");
            JSONObject out = new JSONObject(response);

            //The saved token isn't accepted anymore, ask for a new one and try once more
            JSONArray errors = out.optJSONArray("errors");
            if (attempt == 1 && errors != null && errors.toString().toLowerCase(java.util.Locale.ROOT).contains("jwt")) {
                forgetJsonWebToken(jwtToken);
                continue;
            }
            return out;
        }
    }

    private final Object jwtLock = new Object();
    private String jwt;
    private String jwtArl;
    private long jwtUntil = 0;

    private void forgetJsonWebToken(String old) {
        synchronized (jwtLock) {
            if (old.equals(jwt)) jwt = null;
        }
    }

    // Method to get JSON Web Token, the same one is used until shortly before it expires
    public String getJsonWebToken() throws Exception{
        synchronized (jwtLock) {
            String arl = String.valueOf(this.arl);
            if (jwt != null && System.currentTimeMillis() < jwtUntil && arl.equals(jwtArl)) return jwt;
            String urlString = "https://auth.deezer.com/login/arl?jo=p&rto=c&i=c";
            Map<String, String> cookies = new HashMap<>();
            cookies.put("Cookie", cookie(sid));
            String response = POST(urlString, "", cookies);
            if (response == null) throw new IOException("No response from Deezer (auth)");

            // Parse JSON and return JWT
            JSONObject body = new JSONObject(response);
            String token = body.has("jwt") ? body.getString("jwt") : "";
            long expires = jwtExpiry(token);
            jwt = expires > 0 ? token : null;
            jwtArl = arl;
            jwtUntil = expires - 30 * 1000;
            return token;
        }
    }

    //Expiry time (ms) written in a JWT, 0 if it has none
    static long jwtExpiry(String token) {
        try {
            String claims = token.split("\\.")[1].replace('-', '+').replace('_', '/');
            String json = new String(base64(claims), StandardCharsets.UTF_8);
            return new JSONObject(json).optLong("exp", 0) * 1000;
        } catch (Exception e) {
            return 0;
        }
    }

    //java.util.Base64 needs Android 8, the app runs from 7
    static byte[] base64(String s) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(s.length());
        int bits = 0, count = 0;
        for (int i = 0; i < s.length() && s.charAt(i) != '='; i++) {
            int v = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".indexOf(s.charAt(i));
            if (v < 0) throw new IllegalArgumentException("Not base64");
            bits = bits << 6 | v;
            count += 6;
            if (count >= 8) {
                count -= 8;
                out.write(bits >> count);
            }
        }
        return out.toByteArray();
    }

    public Lyrics getlyricsNew(String trackId) {
        try {
            // Create the GraphQL query string
            String queryStringGraphQL =
                    "query SynchronizedTrackLyrics($trackId: String!) {" +
                            "  track(trackId: $trackId) {" +
                            "    id" +
                            "    isExplicit" +
                            "    lyrics {" +
                            "      id" +
                            "      copyright" +
                            "      text" +
                            "      writers" +
                            "      synchronizedLines {" +
                            "        lrcTimestamp" +
                            "        line" +
                            "        milliseconds" +
                            "        duration" +
                            "      }" +
                            "    }" +
                            "  }" +
                            "}";

            // Create the request parameters
            Map<String, Object> requestParams = new HashMap<>();
            requestParams.put("operationName", "SynchronizedTrackLyrics");
            Map<String, String> variables = new HashMap<>();
            variables.put("trackId", trackId);
            requestParams.put("variables", variables);
            requestParams.put("query", queryStringGraphQL);

            // Call the API
            JSONObject data = callPipeApi(requestParams);

            // Parse the response into a LyricsFull object
            return new LyricsNew(data);

        } catch (Exception e) {
            e.printStackTrace();
            Lyrics errorLyrics = new LyricsNew();
            errorLyrics.setErrorMessage("An error occurred: " + e.getMessage());
            return errorLyrics;
        }
    }

    //Generate track download URL
    public String generateTrackUrl(String trackId, String md5origin, String mediaVersion, int quality) {
        try {
            int magic = 164;

            ByteArrayOutputStream step1 = new ByteArrayOutputStream();
            step1.write(md5origin.getBytes());
            step1.write(magic);
            step1.write(Integer.toString(quality).getBytes());
            step1.write(magic);
            step1.write(trackId.getBytes());
            step1.write(magic);
            step1.write(mediaVersion.getBytes());
            //Get MD5
            MessageDigest md5 = MessageDigest.getInstance("MD5");
            md5.update(step1.toByteArray());
            byte[] digest = md5.digest();
            String md5hex = DeezerDecryptor.bytesToHex(digest).toLowerCase();

            //Step 2
            ByteArrayOutputStream step2 = new ByteArrayOutputStream();
            step2.write(md5hex.getBytes());
            step2.write(magic);
            step2.write(step1.toByteArray());
            step2.write(magic);

            //Pad step2 with dots, to get correct length
            while(step2.size()%16 > 0) step2.write(46);

            //Prepare AES encryption
            Cipher cipher = Cipher.getInstance("AES/ECB/NoPadding");
            SecretKeySpec key = new SecretKeySpec("jo6aey6haid2Teih".getBytes(), "AES");
            cipher.init(Cipher.ENCRYPT_MODE, key);
            //Encrypt
            StringBuilder step3 = new StringBuilder();
            for (int i=0; i<step2.size()/16; i++) {
                byte[] b = Arrays.copyOfRange(step2.toByteArray(), i*16, (i+1)*16);
                step3.append(DeezerDecryptor.bytesToHex(cipher.doFinal(b)).toLowerCase());
            }
            //Return joined to URL
            return "https://e-cdns-proxy-" + md5origin.charAt(0) + ".dzcdn.net/mobile/1/" + step3;

        } catch (Exception e) {
            e.printStackTrace();
            logger.error("Error generating track URL! ID: " + trackId + " " + e);
        }
        return null;
    }

    // Returns URL and whether encrypted
    public Pair<String, Boolean> getTrackUrl(String trackId, String trackToken, String md5origin, String mediaVersion,
            int quality, int refreshAttempt) throws IOException {
        // Legit url gen
        if (this.licenseToken != null && (quality > 0)) {
            String url = null;
            String format = "FLAC";

            if (quality == 3) {
                format = "MP3_320";
            } else if (quality == 1) {
                format = "MP3_128";
            }

            try {
                //arl cookie
                Map<String, String> cookies = new HashMap<>();
                cookies.put("Cookie", "arl=" + arl);
                // Create track_url payload
                String payload = "{\n" +
                        "\"license_token\": \"" + licenseToken + "\",\n" +
                        "\"media\": [{ \"type\": \"FULL\", \"formats\": [{ \"cipher\": \"BF_CBC_STRIPE\", \"format\": \"" + format + "\"}]}],\n" +
                        "\"track_tokens\": [\"" + trackToken + "\"]\n" +
                        "}";
                String output = POST("https://media.deezer.com/v1/get_url", payload, cookies);
                //No answer isn't "not available", or a short network problem would save a lower quality
                if (output == null) output = POST("https://media.deezer.com/v1/get_url", payload, cookies);
                if (output == null) throw new IOException("No response from Deezer (media)");

                JSONObject result = new JSONObject(output);

                if (result.has("data")){
                    for (int i = 0; i < result.getJSONArray("data").length(); i++){
                        JSONObject data = result.getJSONArray("data").getJSONObject(i);
                        if (data.has("errors")){
                            JSONArray errors = data.getJSONArray("errors");
                            for (int j = 0; j < errors.length(); j++) {
                                JSONObject error = errors.getJSONObject(j);
                                if (error.getInt("code") == 2001 && refreshAttempt < 1) {
                                    // Track token is expired, attempt 1 track data refresh
                                    JSONObject privateJson = callGWAPI("song.getListData", "{\"sng_ids\": [" + trackId + "]}");
                                    JSONObject trackData = privateJson.getJSONObject("results").getJSONArray("data").getJSONObject(0);
                                    trackId = trackData.getString("SNG_ID");
                                    trackToken = trackData.getString("TRACK_TOKEN");
                                    md5origin = trackData.getString("MD5_ORIGIN");
                                    mediaVersion = trackData.getString("MEDIA_VERSION");

                                    // Retry getTrackUrl with refreshed track data and increment retry count
                                    return getTrackUrl(trackId, trackToken, md5origin, mediaVersion, quality, refreshAttempt + 1);
                                }
                            }
                            logger.warn("Failed in getting streaming URL: " + data.get("errors"));
                        }
                        if (data.has("media") && data.getJSONArray("media").length() > 0){
                            url = data.getJSONArray("media").getJSONObject(0).getJSONArray("sources").getJSONObject(0).getString("url");
                            break;
                        }
                    }
                }
            } catch (IOException e) {
                throw e;
            } catch (Exception e) {
                e.printStackTrace();
                logger.warn("Error getting streaming URL: " + e);
            }
            return new Pair<String, Boolean>(url,true);
        }
        // Deprecated Legacy url generation. Seems unavailable now, will probably remove it at some point.
        return new Pair<String, Boolean>(generateTrackUrl(trackId, md5origin, mediaVersion, quality), true);
    }

    public static String sanitize(String input) {
        return PathNames.sanitize(input);
    }

    //Names of the track's contributors, each once (exact match), main artist first
    static java.util.List<String> contributorNames(JSONObject publicTrack) {
        java.util.LinkedHashSet<String> names = new java.util.LinkedHashSet<>();
        String main = optText(publicTrack.optJSONObject("artist"), "name");
        if (main != null) names.add(main);
        JSONArray contributors = publicTrack.optJSONArray("contributors");
        if (contributors != null) {
            for (int i = 0; i < contributors.length(); i++) {
                String name = optText(contributors.optJSONObject(i), "name");
                if (name != null) names.add(name);
            }
        }
        return new java.util.ArrayList<>(names);
    }

    //String value, null if missing, JSON null or empty (Android's optString returns "null" for JSON null)
    static String optText(JSONObject json, String key) {
        if (json == null || !json.has(key) || json.isNull(key)) return null;
        String value = json.optString(key, "").trim();
        return value.isEmpty() ? null : value;
    }

    //Album artist, track's main artist when the album isn't available
    static String albumArtistName(JSONObject publicTrack, JSONObject publicAlbum) {
        String name = (publicAlbum == null || publicAlbum.has("error")) ? null : optText(publicAlbum.optJSONObject("artist"), "name");
        if (name == null) name = optText(publicTrack.optJSONObject("artist"), "name");
        return name;
    }

    //Release date of the track, album's if the track has none (or a placeholder like 0000-00-00)
    static String releaseDate(JSONObject publicTrack, JSONObject publicAlbum) {
        String date = PathNames.date(optText(publicTrack, "release_date"));
        if (date == null && publicAlbum != null && !publicAlbum.has("error"))
            date = PathNames.date(optText(publicAlbum, "release_date"));
        return date;
    }

    public static String generateFilename(String original, JSONObject publicTrack, JSONObject publicAlbum, int newQuality) throws Exception {
        java.util.List<String> names = contributorNames(publicTrack);
        String artist = names.isEmpty() ? "" : names.get(0);
        String feats = names.size() > 1 ? String.join(", ", names.subList(1, names.size())) : "";
        int trackNumber = publicTrack.optInt("track_position", 0);
        String date = releaseDate(publicTrack, publicAlbum);
        String year = PathNames.year(date);
        String albumArtist = albumArtistName(publicTrack, publicAlbum);

        //Longer placeholders first, "%artists%" must not be eaten by "%artist%"
        java.util.LinkedHashMap<String, String> values = new java.util.LinkedHashMap<>();
        values.put("%albumArtist%", sanitize(albumArtist));
        values.put("%artists%", sanitize(String.join(", ", names)));
        values.put("%artist%", sanitize(artist));
        values.put("%feats%", sanitize(feats));
        values.put("%title%", sanitize(publicTrack.getString("title")));
        values.put("%album%", sanitize(publicTrack.getJSONObject("album").getString("title")));
        values.put("%0trackNumber%", String.format(java.util.Locale.ROOT, "%02d", trackNumber));
        values.put("%trackNumber%", Integer.toString(trackNumber));
        values.put("%year%", year == null ? "" : year);
        values.put("%date%", date == null ? "" : date);

        String path = PathNames.fill(original, values);
        if (newQuality == 9) return path + ".flac";
        return path + ".mp3";
    }

    //Deezer patched something so getting metadata of user uploaded MP3s is not working anymore
    public static String generateUserUploadedMP3Filename(String original, String title) {
        java.util.LinkedHashMap<String, String> values = new java.util.LinkedHashMap<>();
        for (String i : new String[]{"%albumArtist%", "%artists%", "%artist%", "%feats%", "%0trackNumber%", "%trackNumber%", "%year%", "%date%", "%album%"})
            values.put(i, "");
        values.put("%title%", sanitize(title));
        //Without extension the media scanner doesn't see it as audio
        return PathNames.fill(original, values) + ".mp3";
    }

    //Tag track with data from API
    public void tagTrack(String path, JSONObject publicTrack, JSONObject publicAlbum, String cover, Lyrics lyricsData, JSONObject privateJson, DownloadService.DownloadSettings settings) throws Exception {
        boolean albumAvailable = publicAlbum != null && !publicAlbum.has("error");
        String separator = settings.artistSeparator;

        //Values to write, null = not written
        String title = settings.tags.title ? optText(publicTrack, "title") : null;
        String album = settings.tags.album ? optText(publicTrack.optJSONObject("album"), "title") : null;
        String artist = null;
        if (settings.tags.artist) {
            java.util.List<String> names = contributorNames(publicTrack);
            if (!names.isEmpty()) artist = String.join(separator, names);
        }
        int position = publicTrack.optInt("track_position", 0);
        String trackNumber = (settings.tags.track && position > 0) ? String.format(java.util.Locale.ROOT, "%02d", position) : null;
        int disk = publicTrack.optInt("disk_number", 0);
        String discNumber = (settings.tags.disc && disk > 0) ? Integer.toString(disk) : null;
        //Music players group albums by album artist, fall back to the track artist rather than leaving it empty
        String albumArtist = settings.tags.albumArtist ? albumArtistName(publicTrack, publicAlbum) : null;
        String releaseDate = releaseDate(publicTrack, publicAlbum);
        String year = settings.tags.date ? PathNames.year(releaseDate) : null;
        String label = (settings.tags.label && albumAvailable) ? optText(publicAlbum, "label") : null;
        String isrc = settings.tags.isrc ? optText(publicTrack, "isrc") : null;
        String upc = (settings.tags.upc && albumAvailable) ? optText(publicAlbum, "upc") : null;
        String trackTotal = (settings.tags.trackTotal && albumAvailable && publicAlbum.optInt("nb_tracks", 0) > 0)
                ? Integer.toString(publicAlbum.optInt("nb_tracks")) : null;
        String bpm = (settings.tags.bpm && publicTrack.has("bpm") && (int)publicTrack.optDouble("bpm", 0) > 0)
                ? Integer.toString((int)publicTrack.optDouble("bpm", 0)) : null;
        String lyrics = settings.tags.lyrics ? unsyncedLyrics(lyricsData) : null;

        //Genres
        String genre = null;
        if (albumAvailable && settings.tags.genre) {
            StringBuilder genres = new StringBuilder();
            JSONArray genreList = publicAlbum.has("genres") ? publicAlbum.getJSONObject("genres").optJSONArray("data") : null;
            for (int i=0; genreList != null && i<genreList.length(); i++) {
                String name = optText(genreList.optJSONObject(i), "name");
                if (name == null) continue;
                if (!genres.toString().contains(name)) {
                    genres.append(", ").append(name);
                }
            }
            if (genres.length() > 2) genre = genres.substring(2);
        }

        //Additional tags from private api
        String composer = null, engineer = null, mixer = null, producer = null, author = null, writer = null;
        if (settings.tags.contributors) {
            try {
                if (privateJson != null && privateJson.has("SNG_CONTRIBUTORS")) {
                    JSONObject contrib = privateJson.getJSONObject("SNG_CONTRIBUTORS");
                    composer = joinContributors(contrib, "composer", separator);
                    engineer = joinContributors(contrib, "engineer", separator);
                    mixer = joinContributors(contrib, "mixer", separator);
                    producer = joinContributors(contrib, "producer", separator);
                    author = joinContributors(contrib, "author", separator);
                    writer = joinContributors(contrib, "writer", separator);
                }
            } catch (Exception e) {
                logger.warn("Error writing contributors data: " + e);
            }
        }

        File coverFile = new File(cover);
        boolean addCover = settings.tags.albumArt && coverFile.exists() && coverFile.length() > 0;

        //MP3: ID3v2.4, all text UTF-8, see Id3v24Writer (Android's media scanner garbles mixed encodings)
        if (path.toLowerCase().endsWith(".mp3")) {
            File file = new File(path);
            Id3v24Writer.Tag tag = Id3v24Writer.read(file);
            if (title != null) tag.setText("TIT2", title);
            if (album != null) tag.setText("TALB", album);
            if (artist != null) tag.setText("TPE1", artist);
            if (trackNumber != null) tag.setText("TRCK", trackTotal != null ? trackNumber + "/" + trackTotal : trackNumber);
            if (discNumber != null) tag.setText("TPOS", discNumber);
            if (albumArtist != null) tag.setText("TPE2", albumArtist);
            if (year != null) tag.setText("TDRC", year);
            if (label != null) tag.setText("TPUB", label);
            if (isrc != null) tag.setText("TSRC", isrc);
            if (upc != null) tag.setUserText("BARCODE", upc);
            if (bpm != null) tag.setText("TBPM", bpm);
            if (genre != null) tag.setText("TCON", genre);
            if (composer != null) tag.setText("TCOM", composer);
            if (engineer != null) tag.setUserText("ENGINEER", engineer);
            if (mixer != null) tag.setUserText("MIXER", mixer);
            if (producer != null) tag.setUserText("PRODUCER", producer);
            if (lyrics != null) tag.setLyrics("eng", "", lyrics);
            if (addCover) {
                try (RandomAccessFile cf = new RandomAccessFile(coverFile, "r")) {
                    byte[] coverData = new byte[(int) cf.length()];
                    cf.readFully(coverData);
                    tag.setCover(coverData);
                } catch (Exception e) {
                    logger.warn("Error reading cover for tagging: " + e);
                }
            }
            Id3v24Writer.write(file, tag);
            //Read back, a file that doesn't carry its tags shows up as unknown artist/album
            Id3v24Writer.Tag written = Id3v24Writer.read(file);
            if ((title != null && written.getText("TIT2") == null)
                    || (artist != null && written.getText("TPE1") == null)
                    || (album != null && written.getText("TALB") == null))
                throw new Exception("Tags missing after writing");
            return;
        }

        //FLAC (Vorbis comments, always UTF-8)
        TagOptionSingleton.getInstance().setAndroid(true);
        AudioFile f = AudioFileIO.read(new File(path));
        //FLAC without a Vorbis comment block has no tag yet
        Tag tag = f.getTagOrCreateAndSetDefault();
        if (title != null) tag.setField(FieldKey.TITLE, title);
        if (album != null) tag.setField(FieldKey.ALBUM, album);
        if (artist != null) tag.addField(FieldKey.ARTIST, artist);
        if (trackNumber != null) tag.setField(FieldKey.TRACK, trackNumber);
        if (discNumber != null) tag.setField(FieldKey.DISC_NO, discNumber);
        if (albumArtist != null) tag.setField(FieldKey.ALBUM_ARTIST, albumArtist);
        if (year != null) tag.setField(FieldKey.YEAR, year);
        if (label != null) tag.setField(FieldKey.RECORD_LABEL, label);
        if (isrc != null) tag.setField(FieldKey.ISRC, isrc);
        if (upc != null) tag.setField(FieldKey.BARCODE, upc);
        if (trackTotal != null) tag.setField(FieldKey.TRACK_TOTAL, trackTotal);
        if (bpm != null) tag.setField(FieldKey.BPM, bpm);
        if (lyrics != null) {
            try {
                tag.setField(FieldKey.LYRICS, Id3v24Writer.cleanMultiline(lyrics));
            } catch (Exception e) {
                Log.w("WARN", "Error adding unsynced lyrics!");
            }
        }
        if (genre != null) tag.setField(FieldKey.GENRE, genre);
        try {
            if (composer != null) tag.setField(FieldKey.COMPOSER, composer);
            if (engineer != null) tag.setField(FieldKey.ENGINEER, engineer);
            if (mixer != null) tag.setField(FieldKey.MIXER, mixer);
            if (producer != null) tag.setField(FieldKey.PRODUCER, producer);
            if (author != null) ((FlacTag) tag).setField("AUTHOR", author);
            if (writer != null) ((FlacTag) tag).setField("WRITER", writer);
        } catch (Exception e) {
            logger.warn("Error writing contributors data: " + e);
        }

        //FLAC Specific tags
        if (settings.tags.date && releaseDate != null) ((FlacTag)tag).setField("DATE", releaseDate);
        //Cover
        if (addCover) {
            try (RandomAccessFile cf = new RandomAccessFile(coverFile, "r")) {
                byte[] coverData = new byte[(int) cf.length()];
                cf.readFully(coverData);
                tag.setField(((FlacTag) tag).createArtworkField(
                        coverData,
                        PictureTypes.DEFAULT_ID,
                        ImageFormats.MIME_TYPE_JPEG,
                        "cover",
                        settings.albumArtResolution,
                        settings.albumArtResolution,
                        24,
                        0
                ));
            } catch (Exception e) {
                logger.warn("Error writing coverFile artwork: " + e);
            }
        }

        //Save
        AudioFileIO.write(f);

        //Read back
        Tag written = AudioFileIO.read(new File(path)).getTag();
        if (written == null
                || (title != null && written.getFirst(FieldKey.TITLE).isEmpty())
                || (artist != null && written.getFirst(FieldKey.ARTIST).isEmpty())
                || (album != null && written.getFirst(FieldKey.ALBUM).isEmpty()))
            throw new Exception("Tags missing after writing");
    }

    //Plain lyrics for the tag, built from synced lines if Deezer only has those
    static String unsyncedLyrics(Lyrics lyricsData) {
        if (lyricsData == null) return null;
        String text = lyricsData.getUnsyncedLyrics();
        if (text != null && !text.trim().isEmpty() && !text.equals("null")) return text;
        if (lyricsData.getSyncedLyrics() == null || lyricsData.getSyncedLyrics().isEmpty()) return null;
        StringBuilder out = new StringBuilder();
        for (SynchronizedLyric line : lyricsData.getSyncedLyrics()) {
            if (line.getText() == null) continue;
            if (out.length() > 0) out.append('\n');
            out.append(line.getText());
        }
        String joined = out.toString().trim();
        return joined.isEmpty() ? null : joined;
    }

    //True if the file carries a title tag (files from older versions may have none)
    static boolean hasTitleTag(File file) {
        try {
            if (file.getName().toLowerCase().endsWith(".mp3"))
                return Id3v24Writer.read(file).getText("TIT2") != null;
            TagOptionSingleton.getInstance().setAndroid(true);
            Tag tag = AudioFileIO.read(file).getTag();
            return tag != null && !tag.getFirst(FieldKey.TITLE).isEmpty();
        } catch (Exception e) {
            return false;
        }
    }

    //Contributors of a role joined with separator, null if none
    private static String joinContributors(JSONObject contrib, String role, String separator) throws JSONException {
        if (!contrib.has(role)) return null;
        JSONArray names = contrib.getJSONArray(role);
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < names.length(); i++)
            out.append(separator).append(names.getString(i));
        return out.length() > 2 ? out.substring(separator.length()) : null;
    }

    //Create JSON file, privateJsonData = `song.getLyrics`
    public static String generateLRC(Lyrics lyricsData, JSONObject publicTrack) throws Exception {
        StringBuilder output = new StringBuilder();

        //Metadata, same text rules as the tags (NFC, no control characters)
        output.append("[ar:").append(Id3v24Writer.clean(String.join(", ", contributorNames(publicTrack)))).append("]\r\n");
        output.append("[al:").append(Id3v24Writer.clean(optText(publicTrack.optJSONObject("album"), "title"))).append("]\r\n");
        output.append("[ti:").append(Id3v24Writer.clean(optText(publicTrack, "title"))).append("]\r\n");
        int duration = publicTrack.optInt("duration", 0);
        if (duration > 0)
            output.append(String.format(java.util.Locale.ROOT, "[length:%02d:%02d]\r\n", duration / 60, duration % 60));

        //Lines, timestamp built from milliseconds if Deezer didn't send one
        if (lyricsData.getSyncedLyrics() != null) {
            for (SynchronizedLyric lyric : lyricsData.getSyncedLyrics()) {
                if (lyric.getText() == null) continue;
                String timestamp = lyric.getLrcTimestamp();
                if (timestamp == null || !timestamp.matches("\\[\\d+:\\d{2}(\\.\\d{1,3})?]"))
                    timestamp = lrcTimestamp(lyric.getOffset());
                output.append(timestamp).append(Id3v24Writer.clean(lyric.getText())).append("\r\n");
            }
        }
        return output.toString();
    }

    //[mm:ss.xx]
    static String lrcTimestamp(long ms) {
        if (ms < 0) ms = 0;
        return String.format(java.util.Locale.ROOT, "[%02d:%02d.%02d]", ms / 60000, (ms / 1000) % 60, (ms % 1000) / 10);
    }

    static class QualityInfo {
        int quality;
        String md5origin;
        String mediaVersion;
        String trackId;
        String trackToken;
        int initialQuality;
        DownloadLog logger;
        boolean encrypted;

        QualityInfo(int quality, String trackId, String trackToken, String md5origin, String mediaVersion, DownloadLog logger) {
            this.quality = quality;
            this.initialQuality = quality;
            this.trackId = trackId;
            this.trackToken = trackToken;
            this.mediaVersion = mediaVersion;
            this.md5origin = md5origin;
            this.logger = logger;
        }

        //Address of the track in the wanted quality or the next lower one there is, null if there is none.
        //IOException if Deezer couldn't be asked
        String fallback(Deezer deezer) throws IOException {
            //Quality fallback
            try {
                String url = qualityFallback(deezer);
                //No quality
                if (quality == -1)
                    throw new Exception("No quality to fallback to!");

                //Success
                return url;
            } catch (IOException e) {
                throw e;
            } catch (Exception e) {
                logger.warn("Quality fallback failed! ID: " + trackId + " " + e);
                quality = initialQuality;
            }

            //Track ID Fallback
            JSONObject privateJson = null;
            try {
                //Fetch meta
                JSONObject privateRaw = deezer.callGWAPI("deezer.pageTrack", "{\"sng_id\": \"" + trackId + "\"}");
                privateJson = privateRaw.getJSONObject("results").getJSONObject("DATA");
                if (privateJson.has("FALLBACK")) {
                    //Fetch new track
                    String fallbackId = privateJson.getJSONObject("FALLBACK").getString("SNG_ID");
                    if (!fallbackId.equals(trackId)) {
                        JSONObject newPrivate = deezer.callGWAPI("song.getListData", "{\"sng_ids\": [" + fallbackId + "]}");
                        JSONObject trackData = newPrivate.getJSONObject("results").getJSONArray("data").getJSONObject(0);
                        trackId = trackData.getString("SNG_ID");
                        trackToken = trackData.getString("TRACK_TOKEN");
                        md5origin = trackData.getString("MD5_ORIGIN");
                        mediaVersion = trackData.getString("MEDIA_VERSION");
                        return fallback(deezer);
                    }
                }
            } catch (IOException e) {
                throw e;
            } catch (Exception e) {
                logger.error("ID fallback failed! ID: " + trackId + " " + e);
            }

            return null;
        }

        private String qualityFallback(Deezer deezer) throws Exception {
            Pair<String,Boolean> urlGen = deezer.getTrackUrl(trackId, trackToken, md5origin, mediaVersion, quality, 0);
            this.encrypted = urlGen.second;

            // initialise as "404 Not Found"
            int urlResponseCode = 404;

            if (urlGen.first != null) {
                //Create HEAD requests to check if exists
                URL url = new URL(urlGen.first);
                HttpsURLConnection connection = (HttpsURLConnection) url.openConnection();
                connection.setRequestMethod("HEAD");
                connection.setConnectTimeout(20000);
                connection.setReadTimeout(20000);
                connection.setRequestProperty("User-Agent", USER_AGENT);
                connection.setRequestProperty("Accept-Language", "*");
                connection.setRequestProperty("Accept", "*/*");
                try {
                    urlResponseCode = connection.getResponseCode();
                } finally {
                    connection.disconnect();
                }
            }
            //Track not available
            if (urlResponseCode > 400) {
                logger.warn("Quality fallback, response code: " + urlResponseCode + ", current: " + quality);
                //-1 if no quality available
                if (quality == 1) {
                    quality = -1;
                    return null;
                }
                if (quality == 3) quality = 1;
                if (quality == 9) quality = 3;
                return qualityFallback(deezer);
            }
            return urlGen.first;
        }

    }
}
