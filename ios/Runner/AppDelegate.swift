import Flutter
import UIKit
import UserNotifications

// Classic (pre-scene) Flutter app delegate. Courier builds with Flutter 3.35,
// which has no FlutterImplicitEngineDelegate / FlutterSceneDelegate, so the
// newer template that `flutter create` 3.44 writes does not compile here.
@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    // Lets Dart ask whether GoogleService-Info.plist was bundled for this
    // flavor. Without the file, Firebase's native setup raises an Objective-C
    // exception that Dart cannot catch, so main.dart checks first and simply
    // runs without push instead of crashing at launch.
    if let registrar = self.registrar(forPlugin: "JarzIosConfig") {
      let channel = FlutterMethodChannel(
        name: "com.orderjarz.courier/ios_config",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "hasFirebasePlist":
          result(Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    // Foreground presentation and taps are handled by firebase_messaging.
    UNUserNotificationCenter.current().delegate = self
    application.registerForRemoteNotifications()

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
