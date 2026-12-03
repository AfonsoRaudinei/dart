import Flutter
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let reportHtmlPdfChannelName = "soloforte/report_html_pdf"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    syncKeyWindowToAppDelegate()
    return ok
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    syncKeyWindowToAppDelegate()
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "SoloForteReportHtmlPdf")!.messenger()
  let channel = FlutterMethodChannel(name: reportHtmlPdfChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleReportHtmlPdfCall(call, result: result)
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

    if #available(iOS 14.0, *) {
      convertHtmlToPdfWithCreatePdf(html: html, host: root, result: result)
    } else {
      convertHtmlToPdfLegacyPrintRenderer(html: html, host: root, result: result)
    }
  }

  @available(iOS 14.0, *)
  private func convertHtmlToPdfWithCreatePdf(
    html: String,
    host: UIViewController,
    result: @escaping FlutterResult
  ) {
    let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    webView.isHidden = true
    webView.tag = 91_001
    host.view.addSubview(webView)

    webView.loadHTMLString(html, baseURL: Bundle.main.bundleURL)

    DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak webView] in
      guard let webView = webView else {
        result(FlutterError(code: "pdf_failed", message: "WebView liberada", details: nil))
        return
      }
      let config = WKPDFConfiguration()
      webView.createPDF(configuration: config) { pdfResult in
        webView.removeFromSuperview()
        switch pdfResult {
        case .success(let data):
          result(FlutterStandardTypedData(bytes: data))
        case .failure(let error):
          result(
            FlutterError(
              code: "pdf_failed",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
    }
  }

  private func convertHtmlToPdfLegacyPrintRenderer(
    html: String,
    host: UIViewController,
    result: @escaping FlutterResult
  ) {
    let webView = WKWebView(frame: host.view.bounds)
    webView.isHidden = true
    host.view.addSubview(webView)
    webView.loadHTMLString(html, baseURL: Bundle.main.bundleURL)

    DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
      let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
      let renderer = UIPrintPageRenderer()
      renderer.addPrintFormatter(webView.viewPrintFormatter(), startingAtPageAt: 0)
      renderer.setValue(pageRect, forKey: "paperRect")
      renderer.setValue(pageRect.insetBy(dx: 0, dy: 0), forKey: "printableRect")

      let pdfData = NSMutableData()
      UIGraphicsBeginPDFContextToData(pdfData, pageRect, nil)
      for page in 0 ..< renderer.numberOfPages {
        UIGraphicsBeginPDFPage()
        renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
      }
      UIGraphicsEndPDFContext()
      webView.removeFromSuperview()
      result(FlutterStandardTypedData(bytes: pdfData as Data))
    }
  }
}