package r.r.refreezer;

import android.app.Activity;
import android.content.Intent;
import android.media.audiofx.AudioEffect;
import android.os.Environment;
import android.os.StatFs;

import androidx.annotation.NonNull;

import java.io.File;
import java.util.ArrayList;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Small platform features used by lib/utils/native.dart
 */
public class SystemChannel implements MethodChannel.MethodCallHandler {
    private static final String CHANNEL = "r.r.refreezer/system";
    private final Activity activity;

    public SystemChannel(Activity activity) {
        this.activity = activity;
    }

    public void initWith(BinaryMessenger messenger) {
        new MethodChannel(messenger, CHANNEL).setMethodCallHandler(this);
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        switch (call.method) {
            case "musicDirectory":
                result.success(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC).getPath());
                break;
            case "storageDirectories":
                ArrayList<String> dirs = new ArrayList<>();
                for (File dir : activity.getExternalFilesDirs(null)) {
                    //Null when the storage is unmounted
                    if (dir != null) dirs.add(dir.getAbsolutePath());
                }
                result.success(dirs);
                break;
            case "freeSpace":
                String path = call.argument("path");
                if (path == null) path = Environment.getDataDirectory().getPath();
                try {
                    result.success(new StatFs(path).getAvailableBytes());
                } catch (IllegalArgumentException e) {
                    //Path is gone or can't be read
                    result.success(0L);
                }
                break;
            case "webCookies":
                String url = call.argument("url");
                result.success(url == null ? null : android.webkit.CookieManager.getInstance().getCookie(url));
                break;
            case "moveToBack":
                activity.moveTaskToBack(true);
                result.success(null);
                break;
            case "openEqualizer":
                Intent panel = effectIntent(AudioEffect.ACTION_DISPLAY_AUDIO_EFFECT_CONTROL_PANEL, call);
                panel.putExtra(AudioEffect.EXTRA_CONTENT_TYPE, AudioEffect.CONTENT_TYPE_MUSIC);
                try {
                    activity.startActivityForResult(panel, 0);
                    result.success(null);
                } catch (android.content.ActivityNotFoundException e) {
                    result.error("EQ", "No equalizer found!", "This device may lack equalizer functionality.");
                }
                break;
            case "audioSession":
                boolean active = Boolean.TRUE.equals(call.argument("active"));
                activity.getApplicationContext().sendBroadcast(effectIntent(active
                        ? AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION
                        : AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION, call));
                result.success(null);
                break;
            default:
                result.notImplemented();
        }
    }

    private Intent effectIntent(String action, MethodCall call) {
        Integer session = call.argument("session");
        Intent intent = new Intent(action);
        intent.putExtra(AudioEffect.EXTRA_PACKAGE_NAME, activity.getPackageName());
        intent.putExtra(AudioEffect.EXTRA_AUDIO_SESSION, session == null ? 0 : session);
        return intent;
    }
}
