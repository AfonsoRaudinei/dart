import Flutter
import ObjectiveC
import UIKit
import UserNotifications
import WebKit
import webview_flutter_wkwebview

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let reportHtmlPdfChannelName = "soloforte/report_html_pdf"
  private var apnsToken: String?
  private var apnsTokenResult: FlutterResult?
  private var remotePinIds = Set<String>()
  private var pendingReviewStoreTap = false
  private var apnsChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NotificationCenter.default.addObserver(
      self, selector: #selector(adoptSceneWindow(_:)),
      name: UIScene.didActivateNotification, object: nil)
    let ok = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let remote = launchOptions?[.remoteNotification] as? [AnyHashable: Any] {
      rememberReviewStore(remote)
    }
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
    registerApns(engineBridge)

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

  private func registerApns(_ engineBridge: FlutterImplicitEngineBridge) {
    let channel = FlutterMethodChannel(
      name: "soloforte/apns",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    apnsChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      if call.method == "token" {
        if let token = self.apnsToken {
          result(token)
        } else {
          self.apnsTokenResult = result
        }
        UIApplication.shared.registerForRemoteNotifications()
        return
      }
      if call.method == "takeRemotePinIds" {
        self.collectDeliveredPinIds { ids in
          let merged = self.remotePinIds.union(ids)
          self.remotePinIds.removeAll()
          result(Array(merged))
        }
        return
      }
      if call.method == "takeReviewStoreTap" {
        let pending = self.pendingReviewStoreTap
        self.pendingReviewStoreTap = false
        result(pending)
        return
      }
      result(FlutterMethodNotImplemented)
    }
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    apnsToken = token
    apnsTokenResult?(token)
    apnsTokenResult = nil
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
    apnsTokenResult?(nil)
    apnsTokenResult = nil
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    rememberPin(notification.request.content.userInfo)
    if notification.request.content.userInfo["occurrence_id"] != nil {
      completionHandler([.banner, .list, .sound])
      return
    }
    if isReviewStore(notification.request.content.userInfo) {
      completionHandler([.banner, .list, .sound])
      return
    }
    super.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler)
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let userInfo = response.notification.request.content.userInfo
    if isReviewStore(userInfo) {
      rememberReviewStore(userInfo)
      apnsChannel?.invokeMethod("reviewStoreTap", arguments: nil)
    } else {
      rememberPin(userInfo)
    }
    super.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
  }

  private func isReviewStore(_ userInfo: [AnyHashable: Any]) -> Bool {
    if let value = userInfo["review_store"] as? String {
      return value.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }
    if let value = userInfo["review_store"] as? NSNumber {
      return value.stringValue == "1" || value.intValue == 1
    }
    return false
  }

  private func rememberReviewStore(_ userInfo: [AnyHashable: Any]) {
    if isReviewStore(userInfo) {
      pendingReviewStoreTap = true
    }
  }

  private func rememberPin(_ userInfo: [AnyHashable: Any]) {
    let id = (userInfo["occurrence_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !id.isEmpty {
      remotePinIds.insert(id)
    }
  }

  private func collectDeliveredPinIds(_ done: @escaping (Set<String>) -> Void) {
    UNUserNotificationCenter.current().getDeliveredNotifications { notes in
      var ids = Set<String>()
      for note in notes {
        let id = (note.request.content.userInfo["occurrence_id"] as? String)?
          .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !id.isEmpty {
          ids.insert(id)
        }
      }
      DispatchQueue.main.async {
        done(ids)
      }
    }
  }
}

private enum AssociatedKeys {
  static var reportPdfRenderer = "soloforte_report_pdf_renderer"
}