import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/utils/webview_snapshot.dart';

/// WebView que renderiza o HTML já injetado da story.
class StoryWebView extends StatefulWidget {
  final String htmlContent;

  const StoryWebView({required this.htmlContent, super.key});

  @override
  State<StoryWebView> createState() => StoryWebViewState();
}

class StoryWebViewState extends State<StoryWebView> {
  /// Tempo para as animações de entrada do `story.html` terminarem.
  static const _entrada = Duration(milliseconds: 1800);

  late final WebViewController _controller;
  bool _loading = true;
  DateTime? _carregadoEm;

  /// PNG da story como está na tela. `null` enquanto ainda carrega.
  Future<Uint8List?> capturePng() async {
    final carregadoEm = _carregadoEm;
    if (_loading || carregadoEm == null) return null;
    final falta = _entrada - DateTime.now().difference(carregadoEm);
    if (falta > Duration.zero) await Future<void>.delayed(falta);
    if (!mounted) return null;
    return captureWebViewPng(_controller);
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(const Color(0xFF0E1117))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _carregadoEm = DateTime.now();
            if (mounted) setState(() => _loading = false);
          },
        ),
      )
      ..loadHtmlString(widget.htmlContent);
  }

  @override
  void didUpdateWidget(covariant StoryWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.htmlContent != widget.htmlContent) {
      setState(() => _loading = true);
      _controller.loadHtmlString(widget.htmlContent);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF0E1117),
      child: Stack(
        fit: StackFit.expand,
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const Center(
              child: CircularProgressIndicator(color: Color(0xFFF5B935)),
            ),
        ],
      ),
    );
  }
}
