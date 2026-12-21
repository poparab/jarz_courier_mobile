import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Lets Dart ask whether GoogleService-Info.plist was bundled for this
    // flavor. Without the file, Firebase's native setup raises an Objective-C
    // exception that Dart cannot catch, so main.dart checks first and simply
    // runs without push instead of crashing at launch.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "JarzIosConfig") {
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
  }
}
