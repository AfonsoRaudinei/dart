import Flutter
import UIKit
import WebKit
import webview_flutter_wkwebview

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
    registerWebViewSnapshot(engineBridge)
  }

  /// Captura em PNG a WebView da story (ver `lib/core/utils/webview_snapshot.dart`).
  private func registerWebViewSnapshot(_ engineBridge: FlutterImplicitEngineBridge) {
    let channel = FlutterMethodChannel(
      name: "soloforte/webview_snapshot",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    let registry = engineBridge.pluginRegistry
    channel.setMethodCallHandler { call, result in
      guard call.method == "capture",
        let identifier = call.arguments as? NSNumber,
        let webView = FWFWebViewFlutterWKWebViewExternalAPI.webView(
          forIdentifier: identifier.int64Value, withPluginRegistry: registry)
      else {
        result(FlutterError(code: "unavailable", message: "WebView não encontrada", details: nil))
        return
      }
      webView.takeSnapshot(with: nil) { image, error in
        guard let png = image?.pngData() else {
          result(
            FlutterError(code: "snapshot", message: error?.localizedDescription, details: nil))
          return
        }
        result(FlutterStandardTypedData(bytes: png))
      }
    }
  }
}
