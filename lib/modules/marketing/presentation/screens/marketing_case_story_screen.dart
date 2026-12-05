import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/html_templates/relatorio_html_renderer.dart';
import '../../../../core/state/story_chrome_state.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/case_tipo.dart';
import '../widgets/story_html_injector.dart';
import '../widgets/story_photo_selector.dart';
import '../widgets/story_share_button.dart';
import '../widgets/story_webview.dart';

/// Tela fullscreen da story de um [MarketingCase].
///
/// Retorno ao mapa: SmartButton global (sem FAB local / sem AppBar).
/// Compartilhar e voltar ficam ocultos e aparecem ao tocar na tela.
///
/// O HTML é injetado ao abrir e a cada troca de foto (case Resultado com mais
/// de uma); o compartilhar fotografa a própria WebView.
class MarketingCaseStoryScreen extends ConsumerStatefulWidget {
  final MarketingCase marketingCase;

  const MarketingCaseStoryScreen({required this.marketingCase, super.key});

  @override
  ConsumerState<MarketingCaseStoryScreen> createState() =>
      _MarketingCaseStoryScreenState();
}

class _MarketingCaseStoryScreenState
    extends ConsumerState<MarketingCaseStoryScreen> {
  late Future<String> _htmlFuture;
  late final List<String> _fotos;
  int _foto = 0;

  static const _chromeTimeout = Duration(seconds: 3);

  late final StateController<bool> _chromeHidden;
  final _storyKey = GlobalKey<StoryWebViewState>();
  Timer? _hideTimer;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _chromeHidden = ref.read(storyChromeHiddenProvider.notifier);
    final c = widget.marketingCase;
    _fotos = c.tipo == CaseTipo.resultado ? c.fotosResultadoEfetivas : const [];
    _htmlFuture = _buildInjectedHtml(c);
    // Botões ficam à mostra enquanto carrega (e em erro, para poder voltar).
    _htmlFuture.then((_) {
      if (mounted) _setHidden(true);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _setHidden(bool value) {
    // Com leitor de tela os botões não somem.
    final hidden = value && !MediaQuery.accessibleNavigationOf(context);
    setState(() => _hidden = hidden);
    _chromeHidden.state = hidden;
  }

  void _escolherFoto(int i) {
    _showChrome();
    if (i == _foto) return;
    setState(() {
      _foto = i;
      // O FutureBuilder mantém a story atual na tela até a nova ficar pronta.
      _htmlFuture = _buildInjectedHtml(
        widget.marketingCase,
        fotoResultadoUrl: _fotos[i],
      );
    });
  }

  void _showChrome() {
    _hideTimer?.cancel();
    _setHidden(false);
    _hideTimer = Timer(_chromeTimeout, () {
      if (mounted) _setHidden(true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: const Color(0xFF0E1117),
      resizeToAvoidBottomInset: false,
      body: FutureBuilder<String>(
        future: _htmlFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text(
                'Não foi possível carregar a story.',
                style: TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFFF5B935)),
            );
          }

          final html = snapshot.data!;
          return Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerDown: (_) => _showChrome(),
                child: StoryWebView(key: _storyKey, htmlContent: html),
              ),
              Positioned(
                top: top + 12,
                right: 16,
                child: IgnorePointer(
                  ignoring: _hidden,
                  child: AnimatedOpacity(
                    opacity: _hidden ? 0 : 1,
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOut,
                    child: StoryShareButton(
                      capture: () async => _storyKey.currentState?.capturePng(),
                      caseId: widget.marketingCase.id,
                    ),
                  ),
                ),
              ),
              if (_fotos.length > 1)
                Positioned(
                  top: top + 80,
                  right: 20,
                  child: IgnorePointer(
                    ignoring: _hidden,
                    child: AnimatedOpacity(
                      opacity: _hidden ? 0 : 1,
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOut,
                      child: StoryPhotoSelector(
                        urls: _fotos,
                        selected: _foto,
                        onSelected: _escolherFoto,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<String> _buildInjectedHtml(
  MarketingCase marketingCase, {
  String? fotoResultadoUrl,
}) async {
  final template = await rootBundle.loadString('assets/story.html');
  final logoSrc = await RelatorioHtmlRenderer.assetImageToBase64(
    RelatorioHtmlRenderer.soloForteLogoAsset,
  );

  final fotoPrincipal = await _fotoParaSrc(
    fotoResultadoUrl ?? marketingCase.fotoPrincipalUrl,
  );
  final fotosComparativo = storyFotosAntesDepois(marketingCase);
  final fotoAntes = await _fotoParaSrc(fotosComparativo.antes);
  final fotoDepois = await _fotoParaSrc(fotosComparativo.depois);

  return injectStoryData(
    template,
    marketingCase,
    fotoSrc: fotoPrincipal,
    fotoAntesSrc: fotoAntes,
    fotoDepoisSrc: fotoDepois,
    logoSrc: logoSrc,
  );
}

Future<String?> _fotoParaSrc(String? url) async {
  if (url == null || url.trim().isEmpty) return null;
  final resolved = await RelatorioHtmlRenderer.resolvePhotoSrcForExport(url);
  return resolved.isEmpty ? null : resolved;
}
