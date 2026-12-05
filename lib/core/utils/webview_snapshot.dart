import 'dart:io';

import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

const _channel = MethodChannel('soloforte/webview_snapshot');

/// PNG do que está visível na WebView, na resolução do aparelho.
///
/// Implementação nativa em `AppDelegate.swift` e `MainActivity.kt`.
Future<Uint8List?> captureWebViewPng(WebViewController controller) {
  final platform = controller.platform;
  final identifier = Platform.isIOS
      ? (platform as WebKitWebViewController).webViewIdentifier
      : (platform as AndroidWebViewController).webViewIdentifier;
  return _channel.invokeMethod<Uint8List>('capture', identifier);
}
