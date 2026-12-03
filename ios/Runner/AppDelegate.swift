import Flutter
import ObjectiveC
import UIKit
import WebKit
import webview_flutter_wkwebview

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let reportHtmlPdfChannelName = "soloforte/report_html_pdf"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NotificationCenter.default.addObserver(
      self, selector: #selector(adoptSceneWindow(_:)),
      name: UIScene.didActivateNotification, object: nil)
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    syncKeyWindowToAppDelegate()
    return ok
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    syncKeyWindowToAppDelegate()
  }

  /// Com UIScene a janela é da cena e `delegate.window` fica nil. O
  /// `Printing.convertHtml` (printing 5.14) faz force unwrap dela e fecha o app.
  ///
  /// Só depois da cena ativa: se `window` já tiver rootViewController no
  /// `willConnectTo`, o `FlutterSceneDelegate` recria a janela.
  @objc private func adoptSceneWindow(_ notification: Notification) {
    guard let scene = notification.object as? UIWindowScene,
      let sceneWindow = scene.windows.first(where: {
        $0.rootViewController is FlutterViewController
      })
    else { return }
    window = sceneWindow
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    registerWebViewSnapshot(engineBridge)

    let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "SoloForteReportHtmlPdf")!.messenger()
    let channel = FlutterMethodChannel(name: reportHtmlPdfChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleReportHtmlPdfCall(call, result: result)
    }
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

  private func syncKeyWindowToAppDelegate() {
    guard #available(iOS 13.0, *) else { return }
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    for scene in scenes {
      if let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
        self.window = window
        return
      }
    }
  }

  private func keyWindow() -> UIWindow? {
    if #available(iOS 13.0, *) {
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      for scene in scenes {
        if let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first {
          return window
        }
      }
    }
    return self.window
  }

  private func handleReportHtmlPdfCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "convertHtml" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any],
          let html = args["html"] as? String else {
      result(
        FlutterError(
          code: "invalid_args",
          message: "html obrigatório",
          details: nil
        )
      )
      return
    }

    guard let window = keyWindow(), let root = window.rootViewController else {
      result(
        FlutterError(
          code: "no_window",
          message: "Janela ativa indisponível para gerar PDF",
          details: nil
        )
      )
      return
    }

    func pdfCGFloat(_ key: String, _ fallback: CGFloat) -> CGFloat {
      if let v = args[key] as? Double { return CGFloat(v) }
      if let v = args[key] as? CGFloat { return v }
      if let v = args[key] as? NSNumber { return CGFloat(v.doubleValue) }
      return fallback
    }
    let pageWidth = pdfCGFloat("width", 595.28)
    let pageHeight = pdfCGFloat("height", 841.89)
    let marginLeft = pdfCGFloat("marginLeft", 0)
    let marginTop = pdfCGFloat("marginTop", 0)
    let marginRight = pdfCGFloat("marginRight", 0)
    let marginBottom = pdfCGFloat("marginBottom", 0)

    objc_setAssociatedObject(
      root,
      &AssociatedKeys.reportPdfRenderer,
      ReportHtmlPdfRenderer(
        html: html,
        host: root,
        pageWidth: pageWidth,
        pageHeight: pageHeight,
        marginLeft: marginLeft,
        marginTop: marginTop,
        marginRight: marginRight,
        marginBottom: marginBottom,
        result: { pdfResult in
          objc_setAssociatedObject(
            root,
            &AssociatedKeys.reportPdfRenderer,
            nil,
            .OBJC_ASSOCIATION_RETAIN_NONATOMIC
          )
          result(pdfResult)
        }
      ),
      .OBJC_ASSOCIATION_RETAIN_NONATOMIC
    )
    if let renderer = objc_getAssociatedObject(
      root,
      &AssociatedKeys.reportPdfRenderer
    ) as? ReportHtmlPdfRenderer {
      renderer.start()
    } else {
      result(
        FlutterError(
          code: "pdf_failed",
          message: "Não foi possível iniciar o renderizador de PDF",
          details: nil
        )
      )
    }
  }
}

private enum AssociatedKeys {
  static var reportPdfRenderer = "soloforte_report_pdf_renderer"
}