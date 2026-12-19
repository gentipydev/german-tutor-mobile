import AVFoundation
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// The mic page's channel (lib/live/mic_access.dart), kept for the app's life.
  private var micChannel: FlutterMethodChannel?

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
    // and the app's own page in Settings ("openSettings").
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
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    micChannel = mic
  }
}
