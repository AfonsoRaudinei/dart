import Flutter
import WebKit

/// Rasteriza HTML de relatório em PDF sem o plugin `printing` (UIScene-safe).
final class ReportHtmlPdfRenderer: NSObject, WKNavigationDelegate {
  private let html: String
  private let host: UIViewController
  private let marginLeft: CGFloat
  private let marginTop: CGFloat
  private let marginRight: CGFloat
  private let marginBottom: CGFloat
  private let pageWidth: CGFloat
  private let pageHeight: CGFloat
  private var webView: WKWebView?
  private var result: FlutterResult?
  private var finished = false
  private var timeoutWork: DispatchWorkItem?

  init(
    html: String,
    host: UIViewController,
    pageWidth: CGFloat,
    pageHeight: CGFloat,
    marginLeft: CGFloat,
    marginTop: CGFloat,
    marginRight: CGFloat,
    marginBottom: CGFloat,
    result: @escaping FlutterResult
  ) {
    self.html = html
    self.host = host
    self.pageWidth = pageWidth
    self.pageHeight = pageHeight
    self.marginLeft = marginLeft
    self.marginTop = marginTop
    self.marginRight = marginRight
    self.marginBottom = marginBottom
    self.result = result
    super.init()
  }

  func start() {
    let config = WKWebViewConfiguration()
    config.suppressesIncrementalRendering = false
    // Largura A4 fora da tela — não 1×1 oculto; altura suficiente para layout.
    let frame = CGRect(x: -pageWidth * 2, y: 0, width: pageWidth, height: pageHeight)
    let view = WKWebView(frame: frame, configuration: config)
    view.navigationDelegate = self
    view.isHidden = true
    webView = view
    host.view.addSubview(view)
    view.loadHTMLString(html, baseURL: Bundle.main.bundleURL)

    let timeout = DispatchWorkItem { [weak self] in
      self?.finishWithFailure(code: "pdf_timeout", message: "Tempo esgotado ao preparar o PDF")
    }
    timeoutWork = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: timeout)
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    guard !finished else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak webView] in
      self?.renderPdf(webView: webView)
    }
  }

  func webView(
    _ webView: WKWebView,
    didFail navigation: WKNavigation!,
    withError error: Error
  ) {
    finishWithFailure(
      code: "pdf_nav_failed",
      message: error.localizedDescription
    )
  }

  func webView(
    _ webView: WKWebView,
    didFailProvisionalNavigation navigation: WKNavigation!,
    withError error: Error
  ) {
    finishWithFailure(
      code: "pdf_nav_failed",
      message: error.localizedDescription
    )
  }

  private func renderPdf(webView: WKWebView?) {
    guard !finished, let webView = webView else { return }

    // UIPrintPageRenderer + viewPrintFormatter: várias páginas e @media print.
    // Evita WKWebView.createPDF(rect:) que limita a uma página A4.
    let paperRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
    let printableRect = paperRect.inset(
      by: UIEdgeInsets(
        top: marginTop,
        left: marginLeft,
        bottom: marginBottom,
        right: marginRight
      )
    )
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
    finishWithSuccess(data: pdfData as Data)
  }

  private func finishWithSuccess(data: Data) {
    guard !finished else { return }
    finished = true
    timeoutWork?.cancel()
    webView?.navigationDelegate = nil
    webView?.removeFromSuperview()
    webView = nil
    result?(FlutterStandardTypedData(bytes: data))
    result = nil
  }

  private func finishWithFailure(code: String, message: String) {
    guard !finished else { return }
    finished = true
    timeoutWork?.cancel()
    webView?.navigationDelegate = nil
    webView?.removeFromSuperview()
    webView = nil
    result?(
      FlutterError(
        code: code,
        message: message,
        details: nil
      )
    )
    result = nil
  }
}