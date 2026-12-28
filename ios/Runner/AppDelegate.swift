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
    let deviceChannel = FlutterMethodChannel(
      name: "sqb.device",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    deviceChannel.setMethodCallHandler { call, result in
      guard call.method == "info" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let device = UIDevice.current
      result(["model": device.model, "os": device.systemVersion])
    }
    let documents = FlutterMethodChannel(
      name: "sqb.lecturer_documents",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    documents.setMethodCallHandler { call, result in
      guard call.method == "open" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
            let raw = args["url"] as? String,
            let url = URL(string: raw),
            url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
            url.user == nil, url.password == nil else {
        result(FlutterError(code: "invalid_url", message: nil, details: nil))
        return
      }
      // Open the temporary export link without forwarding SQB credentials.
      UIApplication.shared.open(url, options: [:]) { opened in
        if opened {
          result(nil)
        } else {
          result(FlutterError(code: "open_failed", message: nil, details: nil))
        }
      }
    }
  }
}
