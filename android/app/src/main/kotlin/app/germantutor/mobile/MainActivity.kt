package app.germantutor.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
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
    }
}
