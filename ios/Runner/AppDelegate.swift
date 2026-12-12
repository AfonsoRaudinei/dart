import Flutter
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

    let pageWidth = CGFloatReportHtmlPdf.arg(args, key: "width", default: 595.28)
    let pageHeight = CGFloatReportHtmlPdf.arg(args, key: "height", default: 841.89)
    let marginLeft = CGFloatReportHtmlPdf.arg(args, key: "marginLeft", default: 0)
    let marginTop = CGFloatReportHtmlPdf.arg(args, key: "marginTop", default: 0)
    let marginRight = CGFloatReportHtmlPdf.arg(args, key: "marginRight", default: 0)
    let marginBottom = CGFloatReportHtmlPdf.arg(args, key: "marginBottom", default: 0)
    let margins = UIEdgeInsets(
      top: marginTop,
      left: marginLeft,
      bottom: marginBottom,
      right: marginRight
    )

    let converter = ReportHtmlPdfConverter(
      html: html,
      host: root,
      pageWidth: pageWidth,
      pageHeight: pageHeight,
      margins: margins,
      result: result
    )
    converter.start()
  }
}

private enum CGFloatReportHtmlPdf {
  static func arg(_ args: [String: Any], key: String, default defaultValue: CGFloat) -> CGFloat {
    guard let raw = args[key] else { return defaultValue }
    if let n = raw as? NSNumber { return CGFloat(truncating: n) }
    if let d = raw as? Double { return CGFloat(d) }
    return defaultValue
  }
}

/// Carrega HTML em `WKWebView` fora da tela e gera PDF após `didFinish`.
private final class ReportHtmlPdfConverter: NSObject, WKNavigationDelegate {
  private let html: String
  private weak var host: UIViewController?
  private let pageWidth: CGFloat
  private let pageHeight: CGFloat
  private let margins: UIEdgeInsets
  private let flutterResult: FlutterResult

  private var webView: WKWebView?
  private var selfRetain: ReportHtmlPdfConverter?

  init(
    html: String,
    host: UIViewController,
    pageWidth: CGFloat,
    pageHeight: CGFloat,
    margins: UIEdgeInsets,
    result: @escaping FlutterResult
  ) {
    self.html = html
    self.host = host
    self.pageWidth = pageWidth
    self.pageHeight = pageHeight
    self.margins = margins
    self.flutterResult = result
  }

  func start() {
    selfRetain = self
    DispatchQueue.main.async { [weak self] in
      self?.beginLoadOnMain()
    }
  }

  private func beginLoadOnMain() {
    guard let host = host else {
      finishWithError(code: "no_window", message: "Host indisponível para PDF")
      return
    }

    // Largura A4 fora da tela — não 1×1 oculto; altura suficiente para layout.
    let frame = CGRect(x: -pageWidth * 2, y: 0, width: pageWidth, height: pageHeight)
    let webView = WKWebView(frame: frame)
    webView.navigationDelegate = self
    self.webView = webView
    host.view.addSubview(webView)
    webView.loadHTMLString(html, baseURL: Bundle.main.bundleURL)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    if #available(iOS 15.0, *) {
      renderWithCreatePdf(webView: webView)
    } else {
      renderWithPrintFormatter(webView: webView)
    }
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    finishWithError(code: "load_failed", message: error.localizedDescription)
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    finishWithError(code: "load_failed", message: error.localizedDescription)
  }

  @available(iOS 15.0, *)
  private func renderWithCreatePdf(webView: WKWebView) {
    let config = WKPDFConfiguration()
    config.rect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
    webView.createPDF(configuration: config) { [weak self] pdfResult in
      switch pdfResult {
      case .success(let data):
        self?.finishWithPdf(data)
      case .failure:
        // Fallback: estilos `@media print` via formatador de impressão.
        DispatchQueue.main.async {
          self?.renderWithPrintFormatter(webView: webView)
        }
      }
    }
  }

  private func renderWithPrintFormatter(webView: WKWebView) {
    let paperRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
    let printableRect = paperRect.inset(by: margins)
    let renderer = UIPrintPageRenderer()
    renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
    renderer.setValue(NSValue(cgRect: paperRect), forKey: "paperRect")
    renderer.setValue(NSValue(cgRect: printableRect), forKey: "printableRect")

    let pdfData = NSMutableData()
    UIGraphicsBeginPDFContextToData(pdfData, paperRect, nil)
    let pageCount = renderer.numberOfPages
    if pageCount > 0 {
      for page in 0 ..< pageCount {
        UIGraphicsBeginPDFPage()
        renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
      }
    } else {
      UIGraphicsBeginPDFPage()
    }
    UIGraphicsEndPDFContext()
    finishWithPdf(pdfData as Data)
  }

  private func finishWithPdf(_ data: Data) {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.detachWebView()
      self.flutterResult(FlutterStandardTypedData(bytes: data))
    }
  }

  private func finishWithError(code: String, message: String) {
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.detachWebView()
      self.flutterResult(
        FlutterError(code: code, message: message, details: nil)
      )
    }
  }

  private func detachWebView() {
    webView?.navigationDelegate = nil
    webView?.removeFromSuperview()
    webView = nil
    selfRetain = nil
  }
}