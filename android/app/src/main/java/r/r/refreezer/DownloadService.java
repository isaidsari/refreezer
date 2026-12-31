package r.r.refreezer;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ServiceInfo;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.media.MediaScannerConnection;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.NetworkInfo;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.IBinder;
import android.os.Message;
import android.os.Messenger;
import android.os.PowerManager;
import android.os.RemoteException;
import android.util.Log;

import androidx.core.app.ActivityCompat;
import androidx.core.app.NotificationCompat;
import androidx.core.app.NotificationManagerCompat;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.channels.FileChannel;
import java.text.DecimalFormat;
import java.util.ArrayList;

import javax.net.ssl.HttpsURLConnection;

import r.r.refreezer.models.Lyrics;
import r.r.refreezer.models.LyricsClassic;

public class DownloadService extends Service {

    //Message commands
    static final int SERVICE_LOAD_DOWNLOADS = 1;
    static final int SERVICE_START_DOWNLOAD = 2;
    static final int SERVICE_ON_PROGRESS = 3;
    static final int SERVICE_SETTINGS_UPDATE = 4;
    static final int SERVICE_STOP_DOWNLOADS = 5;
    static final int SERVICE_ON_STATE_CHANGE = 6;
    static final int SERVICE_REMOVE_DOWNLOAD = 7;
    static final int SERVICE_RETRY_DOWNLOADS = 8;
    static final int SERVICE_REMOVE_DOWNLOADS = 9;

    static final String NOTIFICATION_CHANNEL_ID = "refreezerdownloads";
    //Failed downloads are put back to queue this many times automatically
    static final int MAX_AUTO_RETRIES = 2;
    static final int NOTIFICATION_ID_START = 6969;
    static final int NOTIFICATION_ID_FOREGROUND = NOTIFICATION_ID_START - 1;

    boolean running = false;
    DownloadSettings settings;
    Context context;
    SQLiteDatabase db;
    Deezer deezer = new Deezer();

    Messenger serviceMessenger;
    Messenger activityMessenger;
    NotificationManagerCompat notificationManager;

    ArrayList<Download> downloads = new ArrayList<>();
    //Tracks being worked on, in the order of the queue
    ArrayList<DownloadThread> threads = new ArrayList<>();
    //Tracks prepared ahead of time, so the next audio starts right after the last one.
    //More than one made no difference in tools/download-bench, only more requests at once
    static final int PREPARE_AHEAD = 1;
    //Small requests of a track that don't depend on each other run at the same time
    final java.util.concurrent.ExecutorService requests = java.util.concurrent.Executors.newCachedThreadPool();
    Handler progressUpdateHandler = new Handler();
    DownloadLog logger = new DownloadLog();
    //Keep CPU & network alive while downloading with screen off
    PowerManager.WakeLock wakeLock;
    WifiManager.WifiLock wifiLock;
    boolean foreground = false;
    //Album metadata cache, every track of an album would fetch the same album otherwise
    final java.util.Map<String, JSONObject> albumCache = java.util.Collections.synchronizedMap(
            new java.util.LinkedHashMap<String, JSONObject>(16, 0.75f, true) {
                @Override
                protected boolean removeEldestEntry(java.util.Map.Entry<String, JSONObject> eldest) {
                    return size() > 50;
                }
            });

    public DownloadService() {
    }

    @Override
    public void onCreate() {
        super.onCreate();

        //Setup notifications
        context = this;
        notificationManager = NotificationManagerCompat.from(context);
        createNotificationChannel();
        createProgressUpdateHandler();

        //Setup logger, deezer api
        logger.open(context);
        deezer.init(logger, "");

        cleanCoverCache();

        //Get DB
        DownloadsDatabase dbHelper = new DownloadsDatabase(getApplicationContext());
        db = dbHelper.getWritableDatabase();

        //Locks
        PowerManager powerManager = (PowerManager) getSystemService(Context.POWER_SERVICE);
        wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "refreezer:downloads");
        wakeLock.setReferenceCounted(false);
        WifiManager wifiManager = (WifiManager) getApplicationContext().getSystemService(Context.WIFI_SERVICE);
        if (wifiManager != null) {
            wifiLock = wifiManager.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "refreezer:downloads");
            wifiLock.setReferenceCounted(false);
        }
    }

    @Override
    public void onDestroy() {
        //Back to the queue, not failed
        stop();
        releaseLocks();
        //Cancel notifications
        notificationManager.cancelAll();
        //Logger
        logger.close();
        requests.shutdown();
        super.onDestroy();
    }

    //Android 15+ limits dataSync foreground services to 6h per day
    @Override
    public void onTimeout(int startId, int fgsType) {
        logger.warn("Foreground service timeout reached, stopping downloads");
        stop();
        releaseLocks();
        if (foreground) {
            stopForeground(true);
            foreground = false;
        }
        stopSelf();
    }

    @Override
    public IBinder onBind(Intent intent) {
        //Set messengers
        serviceMessenger = new Messenger(new IncomingHandler(this));
        if (intent != null)
            activityMessenger = intent.getParcelableExtra("activityMessenger");

        return serviceMessenger.getBinder();
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        //Get messenger, keep the current one if intent has none (e.g. startService from updateForeground)
        if (intent != null && intent.hasExtra("activityMessenger")) {
            activityMessenger = intent.getParcelableExtra("activityMessenger");
        }


        //return super.onStartCommand(intent, flags, startId);
        //Prevent battery savers I guess
        return START_STICKY;
    }

    //Android O+ Notifications
    private void createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel channel = new NotificationChannel(NOTIFICATION_CHANNEL_ID, "Downloads", NotificationManager.IMPORTANCE_MIN);
            NotificationManager nManager = getSystemService(NotificationManager.class);
            nManager.createNotificationChannel(channel);
        }
    }

    //Tracks of an album need the same album information and cover at the same moment,
    //the first one fetches it and the others wait for it instead of asking again
    final java.util.concurrent.ConcurrentHashMap<String, Object> fetchLocks = new java.util.concurrent.ConcurrentHashMap<>();

    Object fetchLock(String key) {
        Object lock = new Object();
        Object existing = fetchLocks.putIfAbsent(key, lock);
        return existing == null ? lock : existing;
    }

    JSONObject getAlbumJson(String albumId) throws Exception {
        synchronized (fetchLock("album " + albumId)) {
            return fetchAlbumJson(albumId);
        }
    }

    private JSONObject fetchAlbumJson(String albumId) throws Exception {
        JSONObject album = albumCache.get(albumId);
        if (album != null) return album;
        album = deezer.callPublicAPI("album", albumId);
        JSONObject error = album.optJSONObject("error");
        if (error == null) {
            albumCache.put(albumId, album);
        } else if (error.optInt("code") != 800) {
            //Rate limit / server error: saving now would leave the file without album artist, label, genre...
            throw new java.io.IOException("Album metadata unavailable: " + error);
        }
        //800 = album doesn't exist (anymore), tracks are saved with what the track has
        return album;
    }

    final Object albumCoverLock = new Object();

    //Cover of md5_image in the cache (shared by all tracks of an album), downloaded if needed.
    //null if the track has no cover, IOException if it couldn't be downloaded (network...)
    File fetchCover(String md5) throws Exception {
        if (md5 == null || !md5.matches("[0-9a-fA-F]{8,64}")) return null;
        synchronized (fetchLock("cover " + md5)) {
            return downloadCover(md5);
        }
    }

    private File downloadCover(String md5) throws Exception {
        File dir = new File(getCacheDir(), "covers");
        if (!dir.exists() && !dir.mkdirs() && !dir.exists())
            throw new java.io.IOException("Unable to create cover cache");
        File cached = new File(dir, md5 + "_" + settings.albumArtResolution + ".jpg");
        if (cached.exists() && SaveFiles.isJpeg(cached)) return cached;

        String res = Integer.toString(settings.albumArtResolution);
        URL url = new URL("http://e-cdn-images.deezer.com/images/cover/" + md5 + "/" + res + "x" + res + "-000000-80-0-0.jpg");
        Exception last = null;
        for (int attempt = 1; attempt <= 3; attempt++) {
            //Unique temporary name, other threads may fetch the same cover at the same time
            File tmp = new File(dir, md5 + "_" + res + "." + Thread.currentThread().getId() + ".part");
            HttpURLConnection connection = null;
            try {
                connection = (HttpURLConnection) url.openConnection();
                connection.setConnectTimeout(20000);
                connection.setReadTimeout(20000);
                connection.setRequestMethod("GET");
                connection.connect();
                int code = connection.getResponseCode();
                //No cover for this release
                if (code == HttpURLConnection.HTTP_NOT_FOUND) return null;
                if (code != HttpURLConnection.HTTP_OK) throw new java.io.IOException("HTTP " + code);
                long length = connection.getContentLengthLong();
                long received = 0;
                try (InputStream in = connection.getInputStream(); FileOutputStream out = new FileOutputStream(tmp)) {
                    byte[] buffer = new byte[16 * 1024];
                    int read;
                    while ((read = in.read(buffer)) != -1) {
                        out.write(buffer, 0, read);
                        received += read;
                    }
                    out.getFD().sync();
                }
                if (length >= 0 && received != length)
                    throw new java.io.IOException("Incomplete cover, " + received + " of " + length + " bytes");
                if (!SaveFiles.isJpeg(tmp)) throw new java.io.IOException("Cover isn't a JPEG image");
                if (!tmp.renameTo(cached) && !(cached.exists() && SaveFiles.isJpeg(cached)))
                    throw new java.io.IOException("Unable to save cover");
                return cached;
            } catch (Exception e) {
                last = e;
                if (attempt < 3) {
                    Thread.sleep(2000L * attempt);
                    long deadline = System.currentTimeMillis() + 60 * 1000;
                    while (!isNetworkAvailable() && System.currentTimeMillis() < deadline) Thread.sleep(2000);
                }
            } finally {
                tmp.delete();
                if (connection != null) connection.disconnect();
            }
        }
        throw last;
    }

    //Covers in the cache are only needed while an album downloads
    private void cleanCoverCache() {
        File[] files = new File(getCacheDir(), "covers").listFiles();
        if (files == null) return;
        long cutoff = System.currentTimeMillis() - 24L * 60 * 60 * 1000;
        for (File f : files) {
            if (f.lastModified() < cutoff || f.getName().endsWith(".part")) f.delete();
        }
    }

    boolean isNetworkAvailable() {
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        if (cm == null) return true;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Network network = cm.getActiveNetwork();
            if (network == null) return false;
            NetworkCapabilities capabilities = cm.getNetworkCapabilities(network);
            return capabilities != null && capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET);
        }
        NetworkInfo info = cm.getActiveNetworkInfo();
        return info != null && info.isConnected();
    }

    //Run as foreground service with wake/wifi locks while downloads are active,
    //otherwise Android kills or freezes the service when the screen turns off
    private void updateForeground(boolean active) {
        if (active) {
            if (!wakeLock.isHeld()) wakeLock.acquire();
            if (wifiLock != null && !wifiLock.isHeld()) wifiLock.acquire();
            if (foreground) return;
            try {
                //Make sure service is started (not only bound), so it survives activity unbinding
                startService(new Intent(context, DownloadService.class));
                android.app.Notification notification = new NotificationCompat.Builder(context, NOTIFICATION_CHANNEL_ID)
                        .setContentTitle("Downloading...")
                        .setSmallIcon(R.drawable.ic_logo)
                        .setPriority(NotificationCompat.PRIORITY_MIN)
                        .setOngoing(true)
                        .build();
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(NOTIFICATION_ID_FOREGROUND, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
                } else {
                    startForeground(NOTIFICATION_ID_FOREGROUND, notification);
                }
                foreground = true;
            } catch (Exception e) {
                logger.warn("Unable to start foreground service: " + e);
            }
        } else {
            releaseLocks();
            if (foreground) {
                stopForeground(true);
                foreground = false;
            }
            stopSelf();
        }
    }

    private void releaseLocks() {
        if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();
        if (wifiLock != null && wifiLock.isHeld()) wifiLock.release();
    }

    //Moves the queue on: puts away finished tracks, hands out free audio slots, starts new tracks.
    //Called from the download threads too, whenever one of them gets a step further
    private synchronized void updateQueue() {
        saveFinished();

        if (running && settings != null) {
            int slots = Math.max(1, settings.downloadThreads);
            int downloading = 0, finishing = 0, waiting = 0;
            for (DownloadThread t : threads) {
                if (t.stage == Stage.AUDIO) downloading++;
                else if (t.stage == Stage.FINISH) finishing++;
                else waiting++;
            }
            //Free audio slots go to tracks that have everything they need, in the order of the queue.
            //If the storage can't keep up with decrypting and tagging, the network waits for it
            for (DownloadThread t : threads) {
                if (downloading >= slots || finishing > slots) break;
                if (t.stage != Stage.READY || t.stopDownload) continue;
                t.startAudio();
                downloading++;
                waiting--;
            }
            //Start on new tracks
            int wanted = slots + PREPARE_AHEAD - downloading - waiting;
            for (int i = 0; i < downloads.size() && wanted > 0; i++) {
                Download d = downloads.get(i);
                if (d.state != Download.DownloadState.NONE || d.active) continue;
                d.active = true;
                DownloadThread thread = new DownloadThread(d, settings);
                threads.add(thread);
                thread.start();
                wanted--;
            }
            //As many tracks as there are slots show as downloading, the ones prepared ahead stay queued
            int shown = 0;
            for (DownloadThread t : threads) {
                if (t.download.state == Download.DownloadState.DOWNLOADING) shown++;
            }
            for (DownloadThread t : threads) {
                if (shown >= slots) break;
                if (t.download.state != Download.DownloadState.NONE || t.finished || t.stopDownload) continue;
                t.download.state = Download.DownloadState.DOWNLOADING;
                shown++;
            }
            //Check if last download
            if (threads.isEmpty()) {
                running = false;
            }
        }
        updateForeground(!threads.isEmpty());
        //Send updates to UI
        updateProgress();
        updateState();
    }

    //Removes finished threads, saves their result to the database and the media library
    private void saveFinished() {
        ArrayList<DownloadThread> finished = new ArrayList<>();
        for (DownloadThread t : threads) {
            if (!t.finished) continue;
            finished.add(t);
            Download d = t.download;
            //Failures are often temporary (connection dropped / switched with screen off),
            //put it back to queue a few times before giving up
            if ((d.state == Download.DownloadState.ERROR || d.state == Download.DownloadState.DEEZER_ERROR)
                    && running && d.autoRetries < MAX_AUTO_RETRIES) {
                d.autoRetries++;
                logger.warn("Download failed, retrying automatically (" + d.autoRetries + "/" + MAX_AUTO_RETRIES + ")", d);
                d.state = Download.DownloadState.NONE;
            }
        }
        if (finished.isEmpty()) return;
        //Final state to the UI, while they are still in the list
        updateProgress();
        threads.removeAll(finished);

        //Save to DB. The app writes to the same file from another process, while it adds a long playlist
        //the database can be locked. The state in memory counts until the service restarts
        try {
            db.beginTransaction();
            try {
                for (DownloadThread t : finished) {
                    ContentValues row = new ContentValues();
                    row.put("state", t.download.state.getValue());
                    row.put("quality", t.download.quality);
                    db.update("Downloads", row, "id == ?", new String[]{Integer.toString(t.download.id)});
                }
                db.setTransactionSuccessful();
            } finally {
                db.endTransaction();
            }
        } catch (Exception e) {
            logger.error("Unable to save download state: " + e);
        }

        for (DownloadThread t : finished) {
            t.download.active = false;
            //Update library. ACTION_MEDIA_SCANNER_SCAN_FILE broadcast is ignored on newer Android,
            //and the media store may have indexed the file before tagging (or not noticed the rename),
            //which shows the track as unknown artist/album in music players.
            if (t.download.state == Download.DownloadState.DONE && !t.download.priv && t.outFile != null) {
                MediaScannerConnection.scanFile(context, new String[]{t.outFile.getPath()}, null, null);
            }
        }
    }

    //Send state change to UI
    private synchronized void updateState() {
        Bundle b = new Bundle();
        b.putBoolean("running", running);
        //Get count of not downloaded tracks
        int queueSize = 0;
        for (int i = 0; i < downloads.size(); i++) {
            if (downloads.get(i).state == Download.DownloadState.NONE)
                queueSize++;
        }
        b.putInt("queueSize", queueSize);
        sendMessage(SERVICE_ON_STATE_CHANGE, b);
    }

    //Loads downloads from database
    private synchronized void loadDownloads() {
        Cursor cursor = db.query("Downloads", null, null, null, null, null, null);

        //Index of loaded downloads by id
        java.util.HashMap<Integer, Integer> indexById = new java.util.HashMap<>();
        for (int i = 0; i < downloads.size(); i++)
            indexById.put(downloads.get(i).id, i);

        //Parse downloads
        while (cursor.moveToNext()) {

            //Duplicate check
            int downloadId = cursor.getInt(0);
            Download.DownloadState state = Download.DownloadState.values()[cursor.getInt(4)];
            Integer i = indexById.get(downloadId);
            if (i != null) {
                //Different state, update state, only for finished/error
                if (!downloads.get(i).active && downloads.get(i).state != state && downloads.get(i).state.getValue() >= 3) {
                    downloads.set(i, Download.fromSQL(cursor));
                }
                continue;
            }
            //Add to queue
            indexById.put(downloadId, downloads.size());
            downloads.add(Download.fromSQL(cursor));
        }
        cursor.close();

        updateState();
    }

    //Stop downloads
    private synchronized void stop() {
        running = false;
        for (int i = 0; i < threads.size(); i++) {
            threads.get(i).stopDownload();
        }
        updateState();
    }


    //PREPARE: track information and stream address are fetched
    //READY: waiting for an audio slot, AUDIO: has one, FINISH: slot given back, file is decrypted, tagged and saved
    enum Stage { PREPARE, READY, AUDIO, FINISH }

    //Why a download ended without a file, state is what the UI shows
    static class DownloadFailure extends Exception {
        final Download.DownloadState state;

        DownloadFailure(Download.DownloadState state, String message, Throwable cause) {
            super(cause == null ? message : message + " " + cause, cause);
            this.state = state;
        }
    }

    //Stopped by the user, goes back to the queue
    static class DownloadStopped extends Exception {
    }

    //Downloads one track. Only its audio takes one of the slots the user sets, everything before
    //and after runs beside the audio of other tracks
    public class DownloadThread extends Thread {

        final Download download;
        final DownloadSettings settings;
        File parentDir;
        File outFile;
        JSONObject trackJson;
        JSONObject albumJson;
        volatile JSONObject privateJson;
        volatile Lyrics lyricsData = null;
        volatile boolean stopDownload = false;
        volatile boolean finished = false;
        volatile Stage stage = Stage.PREPARE;
        Deezer.QualityInfo qualityInfo;
        String sURL;
        boolean replaceExisting = false;
        //Running next to the audio
        java.util.concurrent.Future<File> cover;
        java.util.concurrent.Future<?> lyrics, contributors;

        DownloadThread(Download download, DownloadSettings settings) {
            this.download = download;
            this.settings = settings;
        }

        @Override
        public void run() {
            Download.DownloadState result = Download.DownloadState.ERROR;
            try {
                result = process();
            } catch (DownloadStopped | InterruptedException e) {
                result = Download.DownloadState.NONE;
            } catch (DownloadFailure e) {
                logger.error(e.getMessage(), download);
                if (e.getCause() != null) e.getCause().printStackTrace();
                result = stopDownload ? Download.DownloadState.NONE : e.state;
            } catch (Throwable e) {
                //Anything unexpected fails this track only, not the whole service
                logger.error("Unexpected error: " + e, download);
                e.printStackTrace();
                if (stopDownload) result = Download.DownloadState.NONE;
            }
            download.state = result;
            finished = true;
            updateQueue();
        }

        private Download.DownloadState process() throws Exception {
            //No connection (e.g. wifi asleep / switching networks with screen off), wait for it
            waitForNetwork();
            login();
            fetchTrackInfo();
            if (alreadyDownloaded()) return Download.DownloadState.DONE;
            fetchExtras();

            //Temporary encrypted file, quality in name so a partial file of a different quality is never resumed
            File tmpFile = new File(getCacheDir(), download.id + "_" + qualityInfo.trackId + "_" + qualityInfo.quality + ".ENC");
            cleanTmpFiles(tmpFile);

            waitForSlot();
            downloadAudio(tmpFile);
            if (stopDownload) throw new DownloadStopped();

            //Give the slot to the next track, the rest doesn't need the network
            download.state = Download.DownloadState.POST;
            stage = Stage.FINISH;
            updateQueue();
            markComplete(tmpFile);
            finish(tmpFile);
            return Download.DownloadState.DONE;
        }

        private DownloadFailure failure(String message, Throwable cause) {
            return new DownloadFailure(Download.DownloadState.ERROR, message, cause);
        }

        //Request that is tried again if the connection fails, it often does for a moment when
        //the phone changes networks
        private <T> T retrying(java.util.concurrent.Callable<T> request) throws Exception {
            for (int attempt = 1; ; attempt++) {
                try {
                    return request.call();
                } catch (java.io.IOException e) {
                    if (attempt == 3 || stopDownload) throw e;
                    logger.warn("Request failed, trying again: " + e, download);
                    pause(1500L * attempt);
                    waitForNetwork();
                }
            }
        }

        //Result of a request running in the background, with its own exception
        private <T> T await(java.util.concurrent.Future<T> future) throws Exception {
            try {
                return future.get();
            } catch (java.util.concurrent.ExecutionException e) {
                if (e.getCause() instanceof Exception) throw (Exception) e.getCause();
                throw e;
            }
        }

        private void login() throws Exception {
            retrying(() -> {
                deezer.authorize();
                if (!deezer.authorized) throw new java.io.IOException("Unable to log in to Deezer");
                return null;
            });
        }

        //Track and album information and the stream address, both at the same time
        private void fetchTrackInfo() throws Exception {
            java.util.concurrent.Future<JSONObject[]> info = null;
            //Don't fetch meta if user uploaded mp3
            if (!download.isUserUploaded()) {
                info = requests.submit(() -> {
                    JSONObject track = retrying(() -> checked(deezer.callPublicAPI("track", download.trackId)));
                    String albumId = Integer.toString(track.getJSONObject("album").getInt("id"));
                    return new JSONObject[]{track, retrying(() -> getAlbumJson(albumId))};
                });
            }

            Exception addressError = null;
            try {
                fetchAddress();
            } catch (Exception e) {
                addressError = e;
            }
            if (info != null) {
                try {
                    JSONObject[] result = await(info);
                    trackJson = result[0];
                    albumJson = result[1];
                } catch (DownloadStopped | DownloadFailure e) {
                    throw e;
                } catch (Exception e) {
                    throw failure("Unable to fetch track and album metadata!", e);
                }
            }
            if (addressError instanceof DownloadStopped || addressError instanceof DownloadFailure) throw addressError;
            if (addressError instanceof java.io.IOException) throw failure("Unable to get the stream address!", addressError);
            if (addressError != null) throw new DownloadFailure(Download.DownloadState.DEEZER_ERROR, "Fallback failed", addressError);
            if (!download.isUserUploaded()) download.quality = qualityInfo.quality;
        }

        private JSONObject checked(JSONObject track) throws Exception {
            if (track.has("error")) throw new Exception("Track metadata unavailable: " + track.get("error"));
            return track;
        }

        //Stream address in the wanted quality, or the next lower one Deezer has
        private void fetchAddress() throws Exception {
            sURL = retrying(() -> {
                qualityInfo = new Deezer.QualityInfo(download.isUserUploaded() ? 3 : download.quality, download.streamTrackId,
                        download.trackToken, download.md5origin, download.mediaVersion, logger);
                return qualityInfo.fallback(deezer);
            });
            if (sURL == null) throw new Exception("No more to fallback!");
        }

        //Sets the output file. True if it's there already and doesn't have to be replaced
        private boolean alreadyDownloaded() throws Exception {
            if (!download.priv) {
                try {
                    if (download.isUserUploaded()) {
                        outFile = new File(Deezer.generateUserUploadedMP3Filename(download.path, download.title));
                    } else {
                        outFile = new File(Deezer.generateFilename(download.path, trackJson, albumJson, qualityInfo.quality));
                    }
                } catch (Exception e) {
                    throw failure("Error generating track filename (" + download.path + "):", e);
                }
            } else {
                //Private track
                outFile = new File(download.path);
            }
            parentDir = new File(outFile.getParent());
            if (!outFile.exists()) return false;

            //File already exists. It's replaced (only once the new one is complete) when overwriting
            //is enabled, or when it's incomplete / untagged (left by older versions)
            replaceExisting = true;
            if (settings.overwriteDownload) return false;
            if (!isCompleteFile(outFile, qualityInfo.quality)) {
                logger.warn("Existing file looks incomplete, downloading again: " + outFile.getPath(), download);
                return false;
            }
            if (!download.priv && !download.isUserUploaded() && settings.tags.title && !Deezer.hasTitleTag(outFile)) {
                logger.warn("Existing file has no tags, downloading again: " + outFile.getPath(), download);
                return false;
            }
            return true;
        }

        //Cover, lyrics and extra metadata come in next to the audio. The file is never saved without them,
        //if they fail the audio is kept in the cache and the next try goes on from there
        private void fetchExtras() {
            if (download.priv || download.isUserUploaded()) return;
            if (settings.trackCover || settings.tags.albumArt)
                cover = requests.submit(() -> fetchCover(Deezer.optText(trackJson, "md5_image")));
            if (settings.downloadLyrics || settings.tags.lyrics)
                lyrics = requests.submit(this::fetchLyrics);
            //Composer, producer etc. are only in the private API
            if (settings.tags.contributors) {
                contributors = requests.submit(() -> {
                    try {
                        retrying(this::pageTrack);
                    } catch (Exception e) {
                        if (!stopDownload) logger.warn("Unable to fetch contributors! " + e, download);
                    }
                });
            }
        }

        private void waitForSlot() throws Exception {
            stage = Stage.READY;
            updateQueue();
            synchronized (this) {
                while (stage != Stage.AUDIO && !stopDownload) wait();
            }
            if (stopDownload) throw new DownloadStopped();
        }

        //Called with the queue locked
        void startAudio() {
            download.state = Download.DownloadState.DOWNLOADING;
            synchronized (this) {
                stage = Stage.AUDIO;
                notifyAll();
            }
        }

        //Download, retry (resuming) on network errors e.g. when connection drops with screen off
        private void downloadAudio(File tmpFile) throws Exception {
            if (isComplete(tmpFile)) {
                download.filesize = download.received = tmpFile.length();
                return;
            }
            boolean newAddress = false;
            int failures = 0;
            while (!stopDownload) {
                long before = tmpFile.length();
                try {
                    downloadFile(sURL, tmpFile);
                    return;
                } catch (AddressExpired e) {
                    //Waited too long for its turn (or for the network), ask for a fresh one
                    if (newAddress) throw failure("Download error:", e);
                    newAddress = true;
                    int quality = qualityInfo.quality;
                    String trackId = qualityInfo.trackId;
                    try {
                        fetchAddress();
                    } catch (DownloadStopped | DownloadFailure e2) {
                        throw e2;
                    } catch (Exception e2) {
                        throw failure("Download error:", e2);
                    }
                    //Another file than the one this was prepared for, start over
                    if (quality != qualityInfo.quality || !trackId.equals(qualityInfo.trackId))
                        throw failure("Download error:", e);
                } catch (java.io.IOException e) {
                    if (stopDownload) break;
                    //Only tries that got nowhere count, a long file may survive any number of short drops
                    failures = tmpFile.length() - before > 256 * 1024 ? 1 : failures + 1;
                    if (failures >= 5) throw failure("Download error:", e);
                    logger.warn("Download attempt failed, retrying: " + e, download);
                    pause(failures == 1 ? 300 : 1000L << failures);
                    waitForNetwork();
                } catch (Exception e) {
                    throw failure("Download error:", e);
                }
            }
        }

        private void finish(File tmpFile) throws Exception {
            File coverCacheFile = null;
            if (cover != null) {
                try {
                    coverCacheFile = await(cover);
                } catch (Exception e) {
                    throw failure("Error downloading cover!", e);
                }
            }
            if (lyrics != null) await(lyrics);
            if (contributors != null) await(contributors);
            //Stopping may have cut these short. The audio stays in the cache, saving goes on from here next time
            if (stopDownload) throw new DownloadStopped();

            //If exists (duplicate download in DB, finished meanwhile), don't overwrite.
            if (!replaceExisting && outFile.exists()) {
                deleteTmp(tmpFile);
                return;
            }

            //Create dirs
            //(another track of the same album may have just made them)
            if (!parentDir.exists() && !parentDir.mkdirs() && !parentDir.isDirectory()) {
                throw failure("Couldn't create output folder: " + parentDir.getPath() + "!", null);
            }

            //Work on a hidden file next to the output and rename it once everything is done,
            //so an interrupted decrypt/copy/tagging never leaves a broken file under the final name.
            //Keeps the extension, tagger detects format from it.
            File partFile = new File(parentDir, "." + download.id + "_" + outFile.getName());
            partFile.delete();
            try {
                if (qualityInfo.encrypted) {
                    //Decrypt straight into the part file (saves writing the whole track once more).
                    //Track id can change on fallback, key must match the downloaded track
                    new DeezerDecryptor(qualityInfo.trackId).decryptFile(tmpFile.getPath(), partFile.getPath());
                } else if (!tmpFile.renameTo(partFile)) {
                    copyFile(tmpFile, partFile);
                }
                deleteTmp(tmpFile);
            } catch (Exception e) {
                //Don't keep (possibly corrupted) data around
                partFile.delete();
                deleteTmp(tmpFile);
                throw failure("Error decrypting/moving file! " + outFile.getPath() + ",", e);
            }

            //Decrypted data must be the expected format, otherwise (wrong key, error page...) it's garbage
            if (!download.priv && !SaveFiles.isValidAudio(partFile, outFile.getName())) {
                partFile.delete();
                throw failure("Downloaded file isn't valid audio, discarding: " + outFile.getPath(), null);
            }

            //Tags, ignore on user uploaded. Tagging happens on the hidden part file, so the file only
            //appears under its final name with its tags (music apps index it right away)
            if (!download.priv && !download.isUserUploaded()) {
                String coverPath = coverCacheFile == null ? "" : coverCacheFile.getPath();
                Exception tagError = null;
                for (int attempt = 0; attempt < 2; attempt++) {
                    try {
                        deezer.tagTrack(partFile.getPath(), trackJson, albumJson, coverPath, lyricsData, privateJson, settings);
                        tagError = null;
                        break;
                    } catch (Exception e) {
                        tagError = e;
                        logger.warn("Tagging error: " + e, download);
                        e.printStackTrace();
                    }
                }
                if (tagError != null) {
                    //An untagged file shows as unknown artist/album, fail (and retry) instead of saving it
                    partFile.delete();
                    throw failure("Unable to tag file, not saving it:", tagError);
                }
            }

            //On the storage for good before it gets its name
            SaveFiles.sync(partFile);

            //Move to final name
            if (!partFile.renameTo(outFile)) {
                //Some file systems don't replace on rename
                if (!(outFile.delete() && partFile.renameTo(outFile))) {
                    partFile.delete();
                    throw failure("Error renaming file! " + outFile.getPath(), null);
                }
            }

            //Side files, only once the track itself is saved
            if (!download.priv && !download.isUserUploaded()) {
                String base = outFile.getPath().substring(0, outFile.getPath().lastIndexOf('.'));
                //Lyrics file
                if (settings.downloadLyrics) {
                    if (lyricsData == null || !lyricsData.isSynced()) {
                        logger.warn("No synced lyrics for track, skipping lyrics file", download);
                    } else {
                        try {
                            String lrcData = Deezer.generateLRC(lyricsData, trackJson);
                            SaveFiles.writeAtomically(new File(base + ".lrc"), SaveFiles.lrcBytes(lrcData));
                        } catch (Exception e) {
                            logger.warn("Error saving lyrics! " + e, download);
                        }
                    }
                }
                //Track cover
                if (settings.trackCover && coverCacheFile != null) {
                    try {
                        SaveFiles.writeAtomically(new File(base + ".jpg"), SaveFiles.readAll(coverCacheFile));
                    } catch (Exception e) {
                        logger.warn("Error saving track cover! " + e, download);
                    }
                }
                //Album cover
                if (settings.albumCover)
                    downloadAlbumCover(albumJson, coverCacheFile);
            }
        }

        //Download (or resume) url into file, validates the server honored the range and the length
        private void downloadFile(String sURL, File tmpFile) throws Exception {
            long start = tmpFile.exists() ? tmpFile.length() : 0;
            //ETag / Last-Modified of the partial file, server sends the whole file (200) if it changed since
            File validatorFile = new File(tmpFile.getPath() + ".etag");
            String validator = null;
            if (start > 0 && validatorFile.exists()) {
                try {
                    validator = firstLine(validatorFile);
                    if (validator.isEmpty()) validator = null;
                } catch (Exception ignored) {
                }
            }
            HttpsURLConnection connection = openConnection(sURL, start, validator);
            int code = connection.getResponseCode();
            //Range not satisfiable, partial file is invalid
            if (start > 0 && code == 416) {
                connection.disconnect();
                tmpFile.delete();
                start = 0;
                connection = openConnection(sURL, 0, null);
                code = connection.getResponseCode();
            }
            if (code != HttpURLConnection.HTTP_OK && code != HttpURLConnection.HTTP_PARTIAL) {
                connection.disconnect();
                if (code == 401 || code == 403 || code == 404 || code == 410) throw new AddressExpired("HTTP " + code);
                //Server busy, worth another try
                if (code == 429 || code >= 500) throw new java.io.IOException("HTTP " + code);
                throw new Exception("HTTP " + code);
            }
            if (start > 0) {
                if (code == HttpURLConnection.HTTP_OK) {
                    //Server ignored range and sends whole file, start from scratch
                    start = 0;
                } else {
                    String contentRange = connection.getHeaderField("Content-Range");
                    if (contentRange == null || !contentRange.startsWith("bytes " + start + "-")) {
                        //Server didn't resume where we left off, partial file can't be used
                        connection.disconnect();
                        tmpFile.delete();
                        throw new java.io.IOException("Invalid Content-Range: " + contentRange);
                    }
                }
            }
            long contentLength = -1;
            try {
                contentLength = Long.parseLong(connection.getHeaderField("Content-Length"));
            } catch (Exception ignored) {
            }
            //Remember validator of a fresh download for resuming
            if (start == 0) {
                String newValidator = connection.getHeaderField("ETag");
                if (newValidator == null) newValidator = connection.getHeaderField("Last-Modified");
                validatorFile.delete();
                if (newValidator != null) {
                    try (FileOutputStream fos = new FileOutputStream(validatorFile)) {
                        fos.write(newValidator.getBytes());
                    } catch (Exception ignored) {
                    }
                }
            }

            try (InputStream inputStream = connection.getInputStream();
                 FileOutputStream outputStream = new FileOutputStream(tmpFile, start > 0)) {
                //Save total
                download.filesize = start + Math.max(contentLength, 0);
                byte[] buffer = new byte[64 * 1024];
                long received = 0;
                int read;
                while ((read = inputStream.read(buffer)) != -1) {
                    outputStream.write(buffer, 0, read);
                    received += read;
                    download.received = start + received;

                    //Stop/Cancel download, partial file is kept for resuming
                    if (stopDownload) return;
                }
                if (contentLength >= 0 && received != contentLength)
                    throw new java.io.IOException("Incomplete download, received " + received + " of " + contentLength + " bytes");
            } finally {
                connection.disconnect();
            }
        }

        //Second line of the validator file: size of the complete download. Written after the data itself is
        //on the storage, so a track that was cut off while being saved doesn't have to be downloaded again
        private void markComplete(File tmpFile) {
            File validatorFile = new File(tmpFile.getPath() + ".etag");
            try {
                SaveFiles.sync(tmpFile);
                String validator = validatorFile.exists() ? firstLine(validatorFile) : "";
                try (FileOutputStream fos = new FileOutputStream(validatorFile)) {
                    fos.write((validator + "\n" + tmpFile.length() + "\n").getBytes());
                }
            } catch (Exception e) {
                logger.warn("Unable to mark download as complete: " + e, download);
            }
        }

        private boolean isComplete(File tmpFile) {
            File validatorFile = new File(tmpFile.getPath() + ".etag");
            if (!tmpFile.exists() || tmpFile.length() == 0 || !validatorFile.exists()) return false;
            try (java.util.Scanner scanner = new java.util.Scanner(validatorFile)) {
                scanner.nextLine();
                return scanner.hasNextLine() && scanner.nextLine().trim().equals(Long.toString(tmpFile.length()));
            } catch (Exception e) {
                return false;
            }
        }

        private String firstLine(File file) throws Exception {
            try (java.util.Scanner scanner = new java.util.Scanner(file)) {
                return scanner.hasNextLine() ? scanner.nextLine().trim() : "";
            }
        }

        private void deleteTmp(File tmpFile) {
            tmpFile.delete();
            new File(tmpFile.getPath() + ".etag").delete();
        }

        private HttpsURLConnection openConnection(String sURL, long start, String ifRange) throws Exception {
            URL url = new URL(sURL);
            HttpsURLConnection connection = (HttpsURLConnection) url.openConnection();
            //Set headers
            connection.setConnectTimeout(30000);
            connection.setReadTimeout(30000);
            connection.setRequestMethod("GET");
            connection.setRequestProperty("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/79.0.3945.130 Safari/537.36");
            connection.setRequestProperty("Accept-Language", "*");
            connection.setRequestProperty("Accept", "*/*");
            if (start > 0) {
                connection.setRequestProperty("Range", "bytes=" + start + "-");
                if (ifRange != null) connection.setRequestProperty("If-Range", ifRange);
            }
            connection.connect();
            return connection;
        }

        //Waits for a network connection. A track that shows as downloading gives up after 5 minutes,
        //the ones prepared ahead wait until it's their turn
        private void waitForNetwork() throws Exception {
            long waited = 0;
            while (!isNetworkAvailable()) {
                if (stopDownload) throw new DownloadStopped();
                if (waited > 5 * 60 * 1000) throw failure("No network connection", null);
                pause(2000);
                if (download.state != Download.DownloadState.NONE) waited += 2000;
            }
            if (stopDownload) throw new DownloadStopped();
        }

        //Sleeps, stopping the download ends it right away
        private void pause(long ms) throws Exception {
            long end = System.nanoTime() + ms * 1_000_000L;
            synchronized (this) {
                long left;
                while (!stopDownload && (left = (end - System.nanoTime()) / 1_000_000L) > 0) wait(left);
            }
            if (stopDownload) throw new DownloadStopped();
        }

        //Rough check whether an existing file is a complete download, older versions could leave
        //truncated files under the final name. Compares size to the minimum expected for the duration.
        private boolean isCompleteFile(File file, int quality) {
            int duration = trackJson == null ? 0 : trackJson.optInt("duration", 0);
            if (duration <= 0 || download.isUserUploaded()) return file.length() > 0;
            //Minimum kbps: MP3 128 / MP3 320 / FLAC (lossless is rarely below this)
            int minKbps = quality == 1 ? 112 : (quality == 3 ? 280 : 200);
            return file.length() >= (long) duration * minKbps * 1000 / 8;
        }

        private void copyFile(File from, File to) throws Exception {
            try (FileInputStream inputStream = new FileInputStream(from);
                 FileOutputStream outputStream = new FileOutputStream(to)) {
                FileChannel inputChannel = inputStream.getChannel();
                FileChannel outputChannel = outputStream.getChannel();
                long size = inputChannel.size();
                long position = 0;
                while (position < size) {
                    position += inputChannel.transferTo(position, size - position, outputChannel);
                }
                outputStream.getFD().sync();
            }
            if (to.length() != from.length())
                throw new Exception("Size mismatch after copy");
        }

        //Remove leftover temporary files of this download in other qualities / old naming
        private void cleanTmpFiles(File keep) {
            File[] files = getCacheDir().listFiles();
            if (files == null) return;
            for (File f : files) {
                String name = f.getName();
                if ((name.startsWith(download.id + "_") || name.startsWith(download.id + "."))
                        && !f.equals(keep) && !name.equals(keep.getName() + ".etag"))
                    f.delete();
            }
        }

        //Each track has own album art, this is to download cover.jpg
        void downloadAlbumCover(JSONObject albumJson, File trackCover) {
            //Don't download if doesn't have album
            if (!download.path.matches(".*/.*%album%.*/.*")) return;
            File coverFile = new File(parentDir, "cover.jpg");
            //Empty cover.jpg was left by older versions when the download failed
            if (coverFile.exists() && coverFile.length() > 0) return;
            try {
                String md5 = (albumJson == null || albumJson.has("error")) ? null : Deezer.optText(albumJson, "md5_image");
                String trackMd5 = Deezer.optText(trackJson, "md5_image");
                File source = (md5 == null || md5.equals(trackMd5)) ? trackCover : fetchCover(md5);
                if (source == null) return;
                synchronized (DownloadService.this.albumCoverLock) {
                    if (coverFile.exists() && coverFile.length() > 0) return;
                    SaveFiles.writeAtomically(coverFile, SaveFiles.readAll(source));
                }
                //Create .nomedia to not spam gallery
                if (settings.nomediaFiles)
                    new File(parentDir, ".nomedia").createNewFile();
            } catch (Exception e) {
                logger.warn("Error saving album cover! " + e.toString(), download);
            }
        }

        //Fetches lyrics (tag / .lrc), best effort
        private Void fetchLyrics() throws Exception {
            //"No lyrics" is fine, but a failed request (network, session) is retried,
            //otherwise the file would be saved without lyrics it should have
            for (int attempt = 1; ; attempt++) {
                try {
                    Lyrics found = deezer.getlyricsNew(download.trackId);
                    String error = found.getErrorMessage();
                    if (!found.isLoaded()) {
                        if (error != null) {
                            logger.warn("Error getting lyrics from Pipe API: " + error, download);
                            logger.warn("Trying classic API for lyrics");
                        }
                        JSONObject results = pageTrack();
                        if (results.has("LYRICS") && !results.isNull("LYRICS")) found = new LyricsClassic(results.getJSONObject("LYRICS"));
                        //Neither has them, but one didn't say so: ask once more
                        else if (error != null && attempt == 1) throw new java.io.IOException(error);
                    }
                    lyricsData = found;
                    return null;
                } catch (Exception e) {
                    if (stopDownload) throw new DownloadStopped();
                    if (attempt == 3) {
                        logger.error("Unable to fetch lyrics, saving without them: " + e, download);
                        return null;
                    }
                    logger.warn("Unable to fetch lyrics, retrying: " + e, download);
                    pause(1500L * attempt);
                    waitForNetwork();
                }
            }
        }

        final Object pageTrackLock = new Object();
        JSONObject pageTrackResults;

        //deezer.pageTrack results (fetched once), sets privateJson
        private JSONObject pageTrack() throws Exception {
            synchronized (pageTrackLock) {
                if (pageTrackResults == null) {
                    JSONObject raw = deezer.callGWAPI("deezer.pageTrack", "{\"sng_id\": \"" + download.trackId + "\"}");
                    pageTrackResults = raw.getJSONObject("results");
                    privateJson = pageTrackResults.optJSONObject("DATA");
                }
                return pageTrackResults;
            }
        }

        void stopDownload() {
            stopDownload = true;
            synchronized (this) {
                notifyAll();
            }
        }

    }

    //The stream address isn't valid (anymore)
    static class AddressExpired extends Exception {
        AddressExpired(String message) {
            super(message);
        }
    }

    //500ms loop to update notifications and UI
    private void createProgressUpdateHandler() {
        progressUpdateHandler.postDelayed(() -> {
            updateProgress();
            createProgressUpdateHandler();
        }, 500);
    }

    //Updates notification and UI
    private synchronized void updateProgress() {
        if (threads.size() > 0) {
            //Convert threads to bundles, send to activity;
            Bundle b = new Bundle();
            ArrayList<Bundle> down = new ArrayList<>();
            for (int i = 0; i < threads.size(); i++) {
                Download download = threads.get(i).download;
                //Prepared ahead, still queued for the user
                if (download.state == Download.DownloadState.NONE && !threads.get(i).finished) continue;
                //Create bundle
                down.add(createProgressBundle(download));
                //Notification
                updateNotification(download);
            }
            if (down.isEmpty()) return;
            b.putParcelableArrayList("downloads", down);
            sendMessage(SERVICE_ON_PROGRESS, b);
        }
    }

    //Create bundle with download progress & state
    private Bundle createProgressBundle(Download download) {
        Bundle bundle = new Bundle();
        bundle.putInt("id", download.id);
        bundle.putLong("received", download.received);
        bundle.putLong("filesize", download.filesize);
        bundle.putInt("quality", download.quality);
        bundle.putInt("state", download.state.getValue());
        return bundle;
    }

    //Last shown notification progress (state * 1000 + percent) per download, Android drops too frequent updates
    final java.util.HashMap<Integer, Integer> notificationProgress = new java.util.HashMap<>();

    private void updateNotification(Download download) {
        //Cancel notification for done/none/error downloads
        if (download.state == Download.DownloadState.NONE || download.state.getValue() >= 3) {
            if (notificationProgress.remove(download.id) != null)
                notificationManager.cancel(NOTIFICATION_ID_START + download.id);
            return;
        }
        int percent = download.filesize > 0 ? (int) (download.received * 100 / download.filesize) : 0;
        int progressKey = download.state.getValue() * 1000 + percent;
        Integer last = notificationProgress.put(download.id, progressKey);
        if (last != null && last == progressKey) return;

        NotificationCompat.Builder notificationBuilder = new NotificationCompat.Builder(context, DownloadService.NOTIFICATION_CHANNEL_ID)
                .setContentTitle(download.title)
                .setSmallIcon(R.drawable.ic_logo)
                .setPriority(NotificationCompat.PRIORITY_MIN);

        //Show progress when downloading
        if (download.state == Download.DownloadState.DOWNLOADING) {
            if (download.filesize <= 0) download.filesize = 1;
            notificationBuilder.setContentText(String.format("%s / %s", formatFilesize(download.received), formatFilesize(download.filesize)));
            notificationBuilder.setProgress(100, (int) ((download.received / (float) download.filesize) * 100), false);
        }

        //Indeterminate on PostProcess
        if (download.state == Download.DownloadState.POST) {
            //TODO: Use strings
            notificationBuilder.setContentText("Post processing...");
            notificationBuilder.setProgress(1, 1, true);
        }

        if (ActivityCompat.checkSelfPermission(this, android.Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            notificationManager.notify(NOTIFICATION_ID_START + download.id, notificationBuilder.build());
        }

    }

    //https://stackoverflow.com/questions/3263892/format-file-size-as-mb-gb-etc
    public static String formatFilesize(long size) {
        if(size <= 0) return "0B";
        final String[] units = new String[] { "B", "KB", "MB", "GB", "TB" };
        int digitGroups = (int) (Math.log10(size)/Math.log10(1024));
        return new DecimalFormat("#,##0.##").format(size/Math.pow(1024, digitGroups)) + " " + units[digitGroups];
    }

    //Stops preparing tracks that were taken off the queue and deletes their partial files from the cache
    private void forgetRemoved(java.util.Set<String> ids) {
        for (DownloadThread t : threads) {
            if (ids.contains(Integer.toString(t.download.id))) t.stopDownload();
        }
        requests.execute(() -> {
            File[] files = getCacheDir().listFiles();
            if (files == null) return;
            for (File f : files) {
                String name = f.getName();
                int end = name.indexOf('_');
                if (end > 0 && name.contains(".ENC") && ids.contains(name.substring(0, end))) f.delete();
            }
        });
    }

    //Handler for incoming messages
    class IncomingHandler extends Handler {
        IncomingHandler(Context context) {
            context.getApplicationContext();
        }

        @Override
        public void handleMessage(Message msg) {
            synchronized (DownloadService.this) {
                handleMessageLocked(msg);
            }
        }

        private void handleMessageLocked(Message msg) {
            switch (msg.what) {
                //Load downloads from DB
                case SERVICE_LOAD_DOWNLOADS:
                    loadDownloads();
                    break;

                //Start/Resume
                case SERVICE_START_DOWNLOAD:
                    running = true;
                    if (downloads.isEmpty())
                        loadDownloads();
                    updateQueue();
                    updateState();
                    break;

                //Load settings
                case SERVICE_SETTINGS_UPDATE:
                    DownloadSettings updated = DownloadSettings.fromBundle(msg.getData());
                    //Unreadable, keep the ones from before
                    if (updated == null) break;
                    settings = updated;
                    deezer.arl = settings.arl;
                    deezer.contentLanguage = settings.deezerLanguage;
                    break;

                //Stop downloads
                case SERVICE_STOP_DOWNLOADS:
                    stop();
                    break;

                //Remove download
                case SERVICE_REMOVE_DOWNLOAD:
                    int downloadId = msg.getData().getInt("id");
                    for (int i=0; i<downloads.size(); i++) {
                        Download d = downloads.get(i);
                        //Only remove if not downloading
                        if (d.id == downloadId) {
                            if (d.state == Download.DownloadState.DOWNLOADING || d.state == Download.DownloadState.POST) {
                                return;
                            }
                            downloads.remove(i);
                            break;
                        }
                    }
                    //Remove from DB
                    db.delete("Downloads", "id == ?", new String[]{Integer.toString(downloadId)});
                    forgetRemoved(java.util.Collections.singleton(Integer.toString(downloadId)));
                    updateState();
                    break;

                //Retry failed downloads
                case SERVICE_RETRY_DOWNLOADS:
                    db.beginTransaction();
                    for (int i=0; i<downloads.size(); i++) {
                        Download d = downloads.get(i);
                        if (d.state == Download.DownloadState.DEEZER_ERROR || d.state == Download.DownloadState.ERROR) {
                            //Retry only failed
                            d.state = Download.DownloadState.NONE;
                            d.autoRetries = 0;
                            downloads.set(i, d);
                            //Update DB
                            ContentValues values = new ContentValues();
                            values.put("state", 0);
                            db.update("Downloads", values, "id == ?", new String[]{Integer.toString(d.id)});
                        }
                    }
                    db.setTransactionSuccessful();
                    db.endTransaction();
                    updateState();
                    break;

                //Remove downloads by state
                case SERVICE_REMOVE_DOWNLOADS:
                    //Don't remove currently downloading, user has to stop first
                    Download.DownloadState state = Download.DownloadState.values()[msg.getData().getInt("state")];
                    if (state == Download.DownloadState.DOWNLOADING || state == Download.DownloadState.POST) return;

                    db.beginTransaction();
                    //Rebuild list in one pass instead of removing one by one (O(n^2) on long lists)
                    ArrayList<Download> kept = new ArrayList<>(downloads.size());
                    ArrayList<String> removedIds = new ArrayList<>();
                    //The database knows running downloads as queued, they stay
                    StringBuilder busy = new StringBuilder();
                    for (Download d : downloads) {
                        if (d.active && d.state != state) busy.append(busy.length() == 0 ? "" : ",").append(d.id);
                        if (d.state == state) removedIds.add(Integer.toString(d.id));
                        else kept.add(d);
                    }
                    downloads = kept;
                    //In memory state can be newer than DB, delete those rows by id (in batches, SQLite variable limit)
                    for (int from = 0; from < removedIds.size(); from += 500) {
                        java.util.List<String> batch = removedIds.subList(from, Math.min(from + 500, removedIds.size()));
                        String placeholders = android.text.TextUtils.join(",", java.util.Collections.nCopies(batch.size(), "?"));
                        db.delete("Downloads", "id IN (" + placeholders + ")", batch.toArray(new String[0]));
                    }
                    //Delete from DB, done downloads after app restart aren't in downloads array
                    db.delete("Downloads", "state == ? AND id NOT IN (" + busy + ")", new String[]{Integer.toString(msg.getData().getInt("state"))});
                    //Save
                    db.setTransactionSuccessful();
                    db.endTransaction();
                    forgetRemoved(new java.util.HashSet<>(removedIds));
                    updateState();
                    break;

                default:
                    super.handleMessage(msg);
            }
        }
    }

    //Send message to MainActivity
    void sendMessage(int type, Bundle data) {
        if (serviceMessenger != null && activityMessenger != null) {
            Message msg = Message.obtain(null, type);
            msg.setData(data);
            try {
                activityMessenger.send(msg);
            } catch (RemoteException e) {
                e.printStackTrace();
            }
        }
    }

    static class DownloadSettings {

        int downloadThreads;
        boolean overwriteDownload;
        boolean downloadLyrics;
        boolean trackCover;
        String arl;
        boolean albumCover;
        boolean nomediaFiles;
        String artistSeparator;
        int albumArtResolution;
        String deezerLanguage = "en";
        String deezerCountry = "US";
        SelectedTags tags;

        private DownloadSettings(int downloadThreads, boolean overwriteDownload, boolean downloadLyrics, boolean trackCover, String arl, boolean albumCover, boolean nomediaFiles, String artistSeparator, int albumArtResolution, String deezerLanguage, String deezerCountry, SelectedTags tags) {
            this.downloadThreads = downloadThreads;
            this.overwriteDownload = overwriteDownload;
            this.downloadLyrics = downloadLyrics;
            this.trackCover = trackCover;
            this.arl = arl;
            this.albumCover = albumCover;
            this.nomediaFiles = nomediaFiles;
            this.artistSeparator = artistSeparator;
            this.albumArtResolution = albumArtResolution;
            this.deezerLanguage = deezerLanguage;
            this.deezerCountry = deezerCountry;
            this.tags = tags;
        }

        //Parse settings from bundle sent from UI
        static DownloadSettings fromBundle(Bundle b) {
            JSONObject json;
            try {
                json = new JSONObject(b.getString("json"));
                return new DownloadSettings(
                    json.getInt("downloadThreads"),
                    json.getBoolean("overwriteDownload"),
                    json.getBoolean("downloadLyrics"),
                    json.getBoolean("trackCover"),
                    json.getString("arl"),
                    json.getBoolean("albumCover"),
                    json.getBoolean("nomediaFiles"),
                    json.getString("artistSeparator"),
                    json.getInt("albumArtResolution"),
                    json.getString("deezerLanguage"),
                    json.getString("deezerCountry"),
                    new SelectedTags(json.getJSONArray("tags"))
                );
            } catch (Exception e) {
                //Shouldn't happen
                Log.e("ERR", "Error loading settings!");
                return null;
            }
        }
    }

    static class SelectedTags {
        boolean title = false;
        boolean album = false;
        boolean artist = false;
        boolean track = false;
        boolean disc = false;
        boolean albumArtist = false;
        boolean date = false;
        boolean label = false;
        boolean isrc = false;
        boolean upc = false;
        boolean trackTotal = false;
        boolean bpm = false;
        boolean lyrics = false;
        boolean genre = false;
        boolean contributors = false;
        boolean albumArt = false;

        SelectedTags(JSONArray json) {
            //Array of tags, check if exist
            try {
                for (int i=0; i<json.length(); i++) {
                    switch (json.getString(i)) {
                        case "title":
                            title = true; break;
                        case "album":
                            album = true; break;
                        case "artist":
                            artist = true; break;
                        case "track":
                            track = true; break;
                        case "disc":
                            disc = true; break;
                        case "albumArtist":
                            albumArtist = true; break;
                        case "date":
                            date = true; break;
                        case "label":
                            label = true; break;
                        case "isrc":
                            isrc = true; break;
                        case "upc":
                            upc = true; break;
                        case "trackTotal":
                            trackTotal = true; break;
                        case "bpm":
                            bpm = true; break;
                        case "lyrics":
                            lyrics = true; break;
                        case "genre":
                            genre = true; break;
                        case "contributors":
                            contributors = true; break;
                        case "art":
                            albumArt = true; break;
                    }
                }
            } catch (Exception e) {
                //Shouldn't happen
                Log.e("ERR", "Error toggling tag: " +  e.toString());
            }
        }
    }
}

