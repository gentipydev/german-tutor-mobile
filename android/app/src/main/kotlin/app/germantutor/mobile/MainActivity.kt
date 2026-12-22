package app.germantutor.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val inEar = buildSet {
        add(AudioDeviceInfo.TYPE_WIRED_HEADPHONES)
        add(AudioDeviceInfo.TYPE_WIRED_HEADSET)
        add(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP)
        add(AudioDeviceInfo.TYPE_BLUETOOTH_SCO)
        if (Build.VERSION.SDK_INT >= 26) add(AudioDeviceInfo.TYPE_USB_HEADSET)
        if (Build.VERSION.SDK_INT >= 28) add(AudioDeviceInfo.TYPE_HEARING_AID)
        if (Build.VERSION.SDK_INT >= 31) add(AudioDeviceInfo.TYPE_BLE_HEADSET)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The mic page's channel (lib/live/mic_access.dart): the learner's
        // microphone permission, read without asking, and the app's own
        // page in Settings. Android can't tell "never asked" from "don't ask
        // again" without asking, so a mic that isn't allowed is "unknown".
        // And whether the sound goes to headphones (lib/live/audio_route.dart):
        // Android plays there as soon as some are connected.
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
                    "headphones" -> result.success(
                        getSystemService(AudioManager::class.java)
                            .getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                            .any { it.type in inEar }
                    )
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
