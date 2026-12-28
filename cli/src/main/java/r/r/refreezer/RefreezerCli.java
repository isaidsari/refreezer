package r.r.refreezer;

import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

/**
 * Proof of concept: download, decrypt and tag one Deezer track on a plain JVM with the app's own code.
 *
 *   refreezer-cli download <trackId> [--out DIR] [--quality flac|320|128] [--template T]
 *       ARL is read from $REFREEZER_ARL or --arl-file FILE (never from the command line, it ends up in shell history)
 *   refreezer-cli tag <audio file> <track.json> <album.json> [cover.jpg]
 *       tags a local file from saved public API JSON (api.deezer.com/track/ID, /album/ID), no network
 *
 * Not done here (the app's DownloadService has it, a real CLI would share it): resuming partial downloads,
 * queue/database, parallel downloads, lyrics files, album cover file.
 */
public class RefreezerCli {

    public static void main(String[] args) throws Exception {
        if (args.length == 0) {
            usage();
            return;
        }
        switch (args[0]) {
            case "download": download(args); break;
            case "tag": tag(args); break;
            default: usage();
        }
    }

    static void usage() {
        System.err.println("usage:\n  download <trackId> [--out DIR] [--quality flac|320|128] [--template T] [--arl-file FILE]\n"
                + "  tag <audio file> <track.json> <album.json> [cover.jpg]");
        System.exit(2);
    }

    static void tag(String[] args) throws Exception {
        if (args.length < 4) usage();
        JSONObject track = new JSONObject(Files.readString(new File(args[2]).toPath(), StandardCharsets.UTF_8));
        JSONObject album = new JSONObject(Files.readString(new File(args[3]).toPath(), StandardCharsets.UTF_8));
        String cover = args.length > 4 ? args[4] : "";
        Deezer deezer = new Deezer();
        deezer.init(new DownloadLog(), null);
        deezer.tagTrack(args[1], track, album, cover, null, null, new DownloadService.DownloadSettings());
        System.out.println("Tagged " + args[1]);
    }

    static void download(String[] args) throws Exception {
        if (args.length < 2) usage();
        String trackId = args[1];
        String out = ".";
        String template = "%albumArtist%/%album%/%0trackNumber% - %title%";
        int quality = 9;
        String arl = System.getenv("REFREEZER_ARL");
        for (int i = 2; i < args.length - 1; i++) {
            switch (args[i]) {
                case "--out": out = args[++i]; break;
                case "--template": template = args[++i]; break;
                case "--quality":
                    String q = args[++i];
                    quality = q.equals("flac") ? 9 : q.equals("320") ? 3 : 1;
                    break;
                case "--arl-file": arl = Files.readString(new File(args[++i]).toPath()).trim(); break;
            }
        }
        if (arl == null || arl.isEmpty()) {
            System.err.println("No ARL: set REFREEZER_ARL or pass --arl-file");
            System.exit(2);
        }

        DownloadLog log = new DownloadLog();
        Deezer deezer = new Deezer();
        deezer.init(log, arl);
        deezer.authorize();
        if (!deezer.authorized) throw new Exception("Deezer login failed (ARL expired?)");

        //Metadata (public API) + stream data (private API), same calls the app makes
        JSONObject track = deezer.callPublicAPI("track", trackId);
        JSONObject album = deezer.callPublicAPI("album", Integer.toString(track.getJSONObject("album").getInt("id")));
        JSONObject data = deezer.callGWAPI("song.getListData", "{\"sng_ids\": [" + trackId + "]}")
                .getJSONObject("results").getJSONArray("data").getJSONObject(0);

        Deezer.QualityInfo qi = new Deezer.QualityInfo(quality, data.getString("SNG_ID"), data.getString("TRACK_TOKEN"),
                data.getString("MD5_ORIGIN"), data.getString("MEDIA_VERSION"), log);
        String url = qi.fallback(deezer);
        if (url == null) throw new Exception("Track not available in any quality");

        File outFile = new File(Deezer.generateFilename(new File(out, template).getPath(), track, album, qi.quality));
        if (outFile.exists()) {
            System.out.println("Exists, skipping: " + outFile);
            return;
        }
        File dir = outFile.getParentFile();
        if (!dir.exists() && !dir.mkdirs()) throw new Exception("Can't create " + dir);

        File enc = File.createTempFile("refreezer_" + qi.trackId + "_", ".enc");
        File part = new File(dir, "." + outFile.getName() + ".part" + outFile.getName().substring(outFile.getName().lastIndexOf('.')));
        try {
            fetch(url, enc);
            if (qi.encrypted) new DeezerDecryptor(qi.trackId).decryptFile(enc.getPath(), part.getPath());
            else Files.copy(enc.toPath(), part.toPath());

            File cover = File.createTempFile("refreezer_cover_", ".jpg");
            try {
                fetch("https://e-cdns-images.dzcdn.net/images/cover/" + track.getString("md5_image") + "/1400x1400-000000-80-0-0.jpg", cover);
            } catch (Exception e) {
                log.warn("Cover download failed: " + e);
            }
            deezer.tagTrack(part.getPath(), track, album, cover.getPath(), null, null, new DownloadService.DownloadSettings());
            cover.delete();

            if (!part.renameTo(outFile)) throw new Exception("Rename failed: " + outFile);
            System.out.println("Saved " + outFile + " (quality " + qi.quality + ")");
        } finally {
            enc.delete();
            part.delete();
        }
    }

    static void fetch(String url, File to) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(30000);
        c.setReadTimeout(30000);
        c.setRequestProperty("User-Agent", Deezer.USER_AGENT);
        if (c.getResponseCode() != 200) throw new Exception("HTTP " + c.getResponseCode() + " for download");
        try (InputStream in = c.getInputStream(); FileOutputStream fos = new FileOutputStream(to)) {
            in.transferTo(fos);
        } finally {
            c.disconnect();
        }
    }
}
