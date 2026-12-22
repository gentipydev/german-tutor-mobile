package app.germantutor.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The mic page's channel (lib/live/mic_access.dart): the learner's
        // microphone permission, read without asking, and the app's own
        // page in Settings. Android can't tell "never asked" from "don't ask
        // again" without asking, so a mic that isn't allowed is "unknown".
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "deutsch_mit_nico/mic")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(
                        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                            PackageManager.PERMISSION_GRANTED
                        ) "granted" else "unknown"
                    )
                    "openSettings" -> try {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                    else -> result.notImplemented()
                }
            }
        // The screen during a call (lib/live/screen_awake.dart): on, since
        // nobody touches it while they talk; the phone locks itself as
        // always once the call is over.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "deutsch_mit_nico/screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "keepOn") {
                    val keepOn = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments == true) window.addFlags(keepOn)
                    else window.clearFlags(keepOn)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
