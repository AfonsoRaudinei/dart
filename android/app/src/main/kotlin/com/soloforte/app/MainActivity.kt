package com.soloforte.app

import android.graphics.Bitmap
import android.graphics.Canvas
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Captura em PNG a WebView da story (ver lib/core/utils/webview_snapshot.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "soloforte/webview_snapshot")
            .setMethodCallHandler { call, result ->
                val id = (call.arguments as? Number)?.toLong()
                val webView = id?.let { WebViewFlutterAndroidExternalApi.getWebView(flutterEngine, it) }
                if (call.method != "capture" || webView == null || webView.width <= 0 || webView.height <= 0) {
                    result.error("unavailable", "WebView não encontrada", null)
                    return@setMethodCallHandler
                }
                val bitmap = Bitmap.createBitmap(webView.width, webView.height, Bitmap.Config.ARGB_8888)
                webView.draw(Canvas(bitmap))
                val out = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                bitmap.recycle()
                result.success(out.toByteArray())
            }
    }
}
