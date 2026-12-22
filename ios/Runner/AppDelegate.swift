import AVFoundation
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// The mic page's channel (lib/live/mic_access.dart), kept for the app's life.
  private var micChannel: FlutterMethodChannel?
  /// The screen during a call (lib/live/screen_awake.dart), kept as well.
  private var screenChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // The minutes' reminder (flutter_local_notifications): shown, and its
    // tap handled, through the app.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // The learner's microphone permission, read without asking ("status"),
    // the app's own page in Settings ("openSettings"), and whether the sound
    // goes to headphones (lib/live/audio_route.dart).
    let mic = FlutterMethodChannel(
      name: "deutsch_mit_nico/mic",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    mic.setMethodCallHandler { call, result in
      switch call.method {
      case "status":
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: result("granted")
        case .notDetermined: result("undetermined")
        case .denied, .restricted: result("denied")
        @unknown default: result("unknown")
        }
      case "openSettings":
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
          result(false)
          return
        }
        UIApplication.shared.open(url) { opened in result(opened) }
      case "headphones":
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let inEar: Set<AVAudioSession.Port> = [
          .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio,
        ]
        result(!outputs.isEmpty && outputs.allSatisfy { inEar.contains($0.portType) })
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    micChannel = mic

    // On during a call, which nobody touches the screen in; the phone locks
    // itself as always once the call is over.
    let screen = FlutterMethodChannel(
      name: "deutsch_mit_nico/screen",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    screen.setMethodCallHandler { call, result in
      guard call.method == "keepOn", let on = call.arguments as? Bool else {
        result(FlutterMethodNotImplemented)
        return
      }
      UIApplication.shared.isIdleTimerDisabled = on
      result(nil)
    }
    screenChannel = screen
  }
}
