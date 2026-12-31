import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import '../utils/app_logger.dart';
import '../utils/local_media_path_resolver.dart';
import 'report_export_gallery.dart';
import 'report_branding_access.dart';
import 'report_footer_band.dart';
import 'report_header_band.dart';
import 'report_map_links.dart';
import 'report_photo_links.dart';

/// Utilitários base compartilhados por todos os renderers HTML.
/// Não depende de nenhum módulo de domínio.
abstract class RelatorioHtmlRenderer {
  static const _assetsBase = 'assets/html_templates/';
  static const int maxInlineImageBytes = 900 * 1024;
  static const int maxInlineImageDimension = 1600;
  static const baseCssAsset = '${_assetsBase}_sf_document_base.css';
  static const _baseCssToken = '{{sf_base_css}}';
  static final _googleFontsLink = RegExp(
    r'<link\b[^>]*fonts\.(?:googleapis|gstatic)\.com[^>]*>\s*',
    caseSensitive: false,
  );

  static String? _baseCssCache;
  static String? _defaultBannerSrcCache;

  /// Onde entra o selo do logo do emissor, dentro da faixa.
  static const bannerLogoToken = 'report_banner_logo';

  static const _letterheadTag = '<header class="sf-letterhead">';

  /// Carrega o template HTML do asset bundle.
  ///
  /// Injeta a base de documento em `{{sf_base_css}}` e remove `<link>` de
  /// Google Fonts: o WebView abre o HTML offline e a fonte remota não carrega.
  /// Põe a faixa do topo logo antes do timbre — fora do `<header>`: a arte
  /// do emissor ([ReportHeaderBand.current]) ou a faixa laranja padrão
  /// ([reportHeaderBannerAsset]). O selo do logo entra em
  /// `{{report_banner_logo}}` via [brandingPlaceholders]; a marca SoloForte
  /// continua só no rodapé.
  static Future<String> loadTemplate(String filename) async {
    var template = await rootBundle.loadString(
      '$_assetsBase$filename',
      cache: false,
    );
    template = template.replaceAll(_googleFontsLink, '');
    if (template.contains(_baseCssToken)) {
      template = template.replaceAll(_baseCssToken, await _loadBaseCss());
    }
    if (template.contains(_letterheadTag)) {
      template = template.replaceFirst(
        _letterheadTag,
        '${await _bannerHtml()}\n  $_letterheadTag',
      );
    }
    return template;
  }

  /// Faixa do topo do documento (sem texto: `alt` vazio). A arte do emissor
  /// é lida a cada relatório; se o arquivo sumiu, volta à faixa padrão.
  static Future<String> _bannerHtml() async {
    final band = ReportHeaderBand.current;
    var src = '';
    var custom = false;
    if (band.hasCustomArt && ReportBrandingAccess.allowed) {
      src = sanitizePhotoSrc(await photoPathToBase64(band.artPath!.trim()));
      custom = src.isNotEmpty;
    }
    if (!custom) {
      src = _defaultBannerSrcCache ??= await assetImageToBase64(
        reportHeaderBannerAsset,
      );
    }
    final kind = custom ? ' sf-banner--custom' : '';
    return '<div class="sf-banner$kind"><img class="sf-banner-img" '
        'src="$src" alt="" width="1400" height="183">'
        '{{$bannerLogoToken}}</div>';
  }

  static Future<String> _loadBaseCss() async {
    return _baseCssCache ??= await rootBundle.loadString(
      baseCssAsset,
      cache: false,
    );
  }

  /// Substitui todos os {{placeholders}} do template pelos valores do mapa.
  /// Valores nulos são substituídos por string vazia.
  static String replacePlaceholders(
    String template,
    Map<String, String> values,
  ) {
    var result = template;
    for (final entry in values.entries) {
      result = result.replaceAll('{{${entry.key}}}', entry.value);
    }
    return result;
  }

  /// Resolve um bloco Handlebars comentado do tipo:
  /// `<!-- {{#if condicao}} --> ... <!-- {{else}} --> ... <!-- {{/if}} -->`.
  ///
  /// Os templates são HTML estático; sem esta etapa, o navegador exibiria
  /// tanto o bloco verdadeiro quanto o falso porque as marcações são comentários.
  static String resolveIfBlock(
    String template,
    String condition, {
    required bool include,
    String? truthyHtml,
    String falsyHtml = '',
  }) {
    final startToken = '<!-- {{#if $condition}} -->';
    final start = template.indexOf(startToken);
    if (start < 0) return template;

    final parsed = _parseHandlebarsBlock(
      template,
      start: start,
      startTokenLength: startToken.length,
      openingPrefix: '#if ',
      closingToken: '/if',
    );
    if (parsed == null) return template;

    final truthyStart = start + startToken.length;
    final truthyEnd = parsed.elseStart ?? parsed.closeStart;
    final defaultTruthy = template.substring(truthyStart, truthyEnd);
    final replacement = include
        ? (truthyHtml ?? defaultTruthy)
        : (parsed.elseStart == null
              ? falsyHtml
              : template.substring(parsed.elseEnd!, parsed.closeStart));

    return template.replaceRange(start, parsed.closeEnd, replacement);
  }

  /// Resolve um bloco comentado `<!-- {{#each itens}} --> ... <!-- {{/each}} -->`.
  static String resolveEachBlock(
    String template,
    String collection, {
    required String html,
  }) {
    final startToken = '<!-- {{#each $collection}} -->';
    final start = template.indexOf(startToken);
    if (start < 0) return template;

    final parsed = _parseHandlebarsBlock(
      template,
      start: start,
      startTokenLength: startToken.length,
      openingPrefix: '#each ',
      closingToken: '/each',
    );
    if (parsed == null) return template;

    return template.replaceRange(start, parsed.closeEnd, html);
  }

  /// Remove qualquer `{{placeholder}}` remanescente depois da renderização.
  /// Deve ser usado no fim dos renderers para evitar vazamento visual de tokens.
  static String stripUnresolvedPlaceholders(String html) {
    return html.replaceAll(RegExp(r'\{\{[^}]+\}\}'), '');
  }

  static _HandlebarsBlock? _parseHandlebarsBlock(
    String template, {
    required int start,
    required int startTokenLength,
    required String openingPrefix,
    required String closingToken,
  }) {
    final tokenRegex = RegExp(r'<!--\s*\{\{([^}]+)\}\}\s*-->');
    var depth = 0;
    int? elseStart;
    int? elseEnd;

    final contentStart = start + startTokenLength;
    for (final match in tokenRegex.allMatches(template, contentStart)) {
      final token = match.group(1)?.trim() ?? '';
      if (token.startsWith(openingPrefix)) {
        depth++;
        continue;
      }
      if (token == closingToken) {
        if (depth == 0) {
          return _HandlebarsBlock(
            elseStart: elseStart,
            elseEnd: elseEnd,
            closeStart: match.start,
            closeEnd: match.end,
          );
        }
        depth--;
        continue;
      }
      if (token == 'else' && depth == 0) {
        elseStart = match.start;
        elseEnd = match.end;
      }
    }
    return null;
  }

  /// Converte um arquivo de foto local (path) para data URI base64.
  /// Retorna null se o path for nulo ou o arquivo não existir.
  static Future<String?> photoPathToBase64(
    String? path, {
    int maxBytes = maxInlineImageBytes,
    int maxDimension = maxInlineImageDimension,
    int jpegQuality = 78,
  }) async {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final resolved = await LocalMediaPathResolver.resolveLocalPath(path);
    if (resolved == null) return null;
    final file = File(resolved);
    if (!await file.exists()) return null;
    var bytes = await file.readAsBytes();
    var mime = _mimeFromPath(path);

    if (bytes.lengthInBytes > maxBytes) {
      final compressed = _compressImage(
        bytes,
        maxDimension: maxDimension,
        jpegQuality: jpegQuality,
      );
      if (compressed != null) {
        bytes = compressed;
        mime = 'image/jpeg';
      }
    }

    final b64 = base64Encode(bytes);
    return 'data:$mime;base64,$b64';
  }

  /// Converte áudio local (m4a/aac) para data URI — relatório offline.
  static Future<String?> audioPathToBase64(
    String? path, {
    int maxBytes = 2 * 1024 * 1024,
  }) async {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final resolved = await LocalMediaPathResolver.resolveLocalPath(path);
    if (resolved == null) return null;
    final file = File(resolved);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > maxBytes) return null;
    final mime = _audioMimeFromPath(path);
    final b64 = base64Encode(bytes);
    return 'data:$mime;base64,$b64';
  }

  static String _audioMimeFromPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.aac')) return 'audio/aac';
    return 'audio/mp4';
  }

  /// Aceita apenas `data:image/*` gerado internamente ou URLs `https` válidas.
  static String sanitizePhotoSrc(String? src) {
    if (src == null || src.isEmpty) return '';
    if (src.startsWith('data:image/')) return src;

    if (src.contains('"') ||
        src.contains("'") ||
        src.contains('<') ||
        src.contains('>') ||
        src.contains('\\')) {
      return '';
    }

    final uri = Uri.tryParse(src);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return '';
    if (uri.userInfo.isNotEmpty) return '';
    return uri.toString();
  }

  /// Resolve foto local → data URI; remoto → apenas `https` sanitizado.
  static Future<String> resolvePhotoSrc(String? path) async {
    final resolved = await photoPathToBase64(path);
    return sanitizePhotoSrc(resolved);
  }

  /// Resolve foto para export HTML auto-contido (offline-first).
  ///
  /// - Path local → `data:image/*;base64,...`
  /// - URL remota → download + inline base64 (fallback: URL https sanitizada)
  static Future<String> resolvePhotoSrcForExport(
    String? path, {
    Future<Uint8List?> Function(String url)? fetchRemoteBytes,
  }) async {
    if (path == null || path.isEmpty) return '';
    final trimmed = path.trim();
    if (trimmed.startsWith('data:image/')) {
      return sanitizePhotoSrc(trimmed);
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final sanitized = sanitizePhotoSrc(trimmed);
      if (sanitized.isEmpty) return '';
      final fetcher = fetchRemoteBytes ?? _fetchRemotePhotoBytes;
      final bytes = await fetcher(sanitized);
      if (bytes != null && bytes.isNotEmpty) {
        final inlined = _bytesToInlineDataUri(bytes, hintPath: sanitized);
        if (inlined != null) return inlined;
      }
      return sanitized;
    }

    final local = await photoPathToBase64(trimmed);
    return sanitizePhotoSrc(local);
  }

  static Future<Uint8List?> _fetchRemotePhotoBytes(String url) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        return response.bodyBytes;
      }
    } catch (_) {
      // fallback silencioso para URL remota no HTML exportado
    }
    return null;
  }

  static String? _bytesToInlineDataUri(
    Uint8List bytes, {
    required String hintPath,
    int maxBytes = maxInlineImageBytes,
    int maxDimension = maxInlineImageDimension,
    int jpegQuality = 78,
  }) {
    var output = bytes;
    var mime = _mimeFromPath(hintPath);
    if (output.lengthInBytes > maxBytes) {
      final compressed = _compressImage(
        output,
        maxDimension: maxDimension,
        jpegQuality: jpegQuality,
      );
      if (compressed != null) {
        output = compressed;
        mime = 'image/jpeg';
      }
    }
    return 'data:$mime;base64,${base64Encode(output)}';
  }

  static Future<String> assetImageToBase64(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List();
    final mime = _mimeFromPath(assetPath);
    final b64 = base64Encode(bytes);
    return 'data:$mime;base64,$b64';
  }

  static const soloForteLogoAsset = 'assets/images/soloforte_logo.png';
  static const soloForteFooterLogoAsset =
      'assets/images/soloforte_logo_cinza.png';
  static const soloForteQrAsset = 'assets/images/qr_soloforte_ios.png';

  /// Faixa laranja do topo.
  static const reportHeaderBannerAsset =
      'assets/images/relatorio_cabecalho_faixa.jpg';
  static const reportFooterArtAlt =
      'Baixe o SoloForte na App Store e Google Play';
  static String get soloForteAppStoreUrl =>
      ReportPhotoLinks.soloForteAppStoreUrl;

  /// Placeholders de marca SoloForte para todos os HTML de relatório.
  ///
  /// O rodapé ([ReportFooterBand.current]) sempre traz a faixa fina com o
  /// logo dourado do SoloForte e o texto "Baixe o SoloForte", linkando para
  /// a loja; com arte própria enviada pelo emissor, essa arte entra acima
  /// dessa faixa (não no lugar dela). O logo do usuário (arquivo local) vai
  /// sobre a faixa do topo
  /// (`report_banner_logo`) quando [ReportHeaderBand.logoOnBand] está ligado;
  /// desligado, vai no timbre (`report_header_signature`). Sem logo, ambos
  /// ficam vazios.
  /// `customBrandName` continua fora do HTML. O consultor aparece só no
  /// bloco de assinatura — [consultantName] / [consultantRole] não entram
  /// no rodapé. A marca SoloForte permanece só no rodapé.
  static Future<Map<String, String>> brandingPlaceholders({
    String? customBrandName,
    String? customLogoPath,
    String? consultantName,
    String? consultantRole,
  }) async {
    // Marca própria só em plano pago (ADR-012, Adendo 3).
    final logo = ReportBrandingAccess.allowed
        ? await _issuerLogo(customLogoPath)
        : null;
    final logoSrc = logo?.src ?? '';
    if ((customLogoPath ?? '').trim().isNotEmpty && logoSrc.isEmpty) {
      AppLogger.warning(
        'Logo do emissor configurado (${customLogoPath!.trim()}) mas não '
        'entrou no relatório — allowed=${ReportBrandingAccess.allowed}',
        tag: 'RelatorioHtmlRenderer',
      );
    }
    final onBand = logo != null && ReportHeaderBand.current.logoOnBand;
    final geometry = ReportHeaderBand.logoGeometry(
      ReportHeaderBand.current.logoScale,
    );

    return {
      'report_header_signature': logoSrc.isEmpty || onBand
          ? ''
          : '<img class="sf-issuer-logo" src="$logoSrc" alt="">',
      bannerLogoToken: onBand
          ? _bannerBadgeHtml(geometry, logo, logoSrc)
          : '',
      'report_footer_signature': await _footerSignature(),
    };
  }

  /// Monta o selo do logo sobre a faixa com posição/tamanho 100% explícitos
  /// (sem `padding` em CSS — ver nota abaixo) para que o WebView não precise
  /// resolver nada por conteúdo.
  ///
  /// Duas armadilhas de CSS que pareciam "HTML correto, mas invisível":
  /// 1. Largura do selo só com `max-width` força o navegador a calcular a
  ///    largura por "shrink-to-fit" a partir do `<img>` filho — que por sua
  ///    vez depende da altura do selo (uma porcentagem de `.sf-banner`) —
  ///    um ciclo que alguns WebViews não resolvem: a largura colapsa a zero
  ///    e o logo nunca aparece, mesmo com o HTML/CSS corretos. Por isso a
  ///    largura do selo é calculada aqui (altura do selo × proporção real
  ///    do logo) e aplicada como `width` explícito.
  /// 2. `padding` (e `margin`) em porcentagem SEMPRE resolve contra a
  ///    LARGURA do elemento, nunca a altura — mesmo `padding-top`/
  ///    `padding-bottom` (regra do CSS, não bug de navegador). Um
  ///    `padding: 8% ...` pensado como "8% da altura do selo" virava 8% da
  ///    largura da FAIXA (bem maior), estourando a caixa do selo para fora
  ///    da faixa. Por isso o respiro interno (`padYFrac`/`padXFrac`) é
  ///    aplicado aqui, encolhendo a caixa do selo diretamente, em vez de via
  ///    `padding` no CSS.
  static String _bannerBadgeHtml(
    ReportBannerLogoGeometry geometry,
    _IssuerLogo logo,
    String logoSrc,
  ) {
    final slotWidthFrac = (geometry.heightFrac * logo.aspect / ReportHeaderBand.aspectRatio)
        .clamp(0.0, geometry.maxWidthFrac);
    final padYInsetFrac = geometry.padYFrac * geometry.heightFrac;
    final padXInsetFrac = geometry.padXFrac * slotWidthFrac;
    final innerHeightFrac = (geometry.heightFrac - 2 * padYInsetFrac).clamp(
      0.0,
      geometry.heightFrac,
    );
    final innerWidthFrac = (slotWidthFrac - 2 * padXInsetFrac).clamp(
      0.0,
      slotWidthFrac,
    );
    final innerTopFrac = geometry.topFrac + padYInsetFrac;
    final innerLeftFrac = geometry.leftFrac + padXInsetFrac;

    return '<span class="sf-banner-badge" style="'
        'left:${_pct(innerLeftFrac)};'
        'top:${_pct(innerTopFrac)};'
        'height:${_pct(innerHeightFrac)};'
        'width:${_pct(innerWidthFrac)};'
        '"><img class="sf-banner-logo" src="$logoSrc" alt=""></span>';
  }

  static Future<String> _footerSignature() async {
    final brandStrip = await _footerBrandStrip();
    final footerArtSrc = await _footerArtSrc();
    if (footerArtSrc.isEmpty) return brandStrip;
    final artLink =
        '<a class="sf-footer-qr" href="$soloForteAppStoreUrl">'
        '<img class="sf-footer-art" src="$footerArtSrc" '
        'alt="$reportFooterArtAlt" width="${ReportFooterBand.recommendedWidth}" '
        'height="${ReportFooterBand.recommendedHeight}"></a>';
    return '<div class="sf-footer-stack">$artLink$brandStrip</div>';
  }

  /// Faixa fina "Baixe o SoloForte" — sempre presente no rodapé, acima ou
  /// abaixo da arte própria do emissor quando ela existe.
  static Future<String> _footerBrandStrip() async {
    final goldLogoSrc = await assetImageToBase64(soloForteLogoAsset);
    return '<a class="sf-footer-qr sf-footer-qr--brand" '
        'href="$soloForteAppStoreUrl">'
        '<span class="sf-footer-brand">'
        '<img class="sf-footer-brand-logo" src="$goldLogoSrc" alt="">'
        '<span class="sf-footer-brand-text">Baixe o SoloForte</span>'
        '</span></a>';
  }

  static Future<String> _footerArtSrc() async {
    final path = ReportFooterBand.current.artPath?.trim();
    if (path == null || path.isEmpty) return '';
    return sanitizePhotoSrc(await photoPathToBase64(path));
  }

  /// Lado maior do logo do emissor embutido no HTML. O logo só aparece
  /// pequeno (selo sobre a faixa ou timbre) — um upload na resolução
  /// original (até ~1700 px) fica abaixo do limite de bytes que dispara
  /// compressão em [photoPathToBase64] e entra cru no `<img>`; o WebView
  /// trava nesse `<img>` e o logo some. Sempre redimensiona para este
  /// tamanho e mantém PNG (JPEG perderia a transparência).
  static const int _issuerLogoMaxDimension = 400;

  static Future<_IssuerLogo?> _issuerLogo(String? customLogoPath) async {
    final path = customLogoPath?.trim() ?? '';
    if (path.isEmpty) return null;
    final logo = await _issuerLogoPathToBase64(path);
    if (logo == null) return null;
    final src = sanitizePhotoSrc(logo.src);
    if (src.isEmpty) return null;
    return _IssuerLogo(src: src, aspect: logo.aspect);
  }

  static Future<_IssuerLogo?> _issuerLogoPathToBase64(String path) async {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      // Proporção desconhecida sem baixar a imagem: usa 1:1 (quadrado) como
      // estimativa razoável para o cálculo da largura do selo.
      return _IssuerLogo(src: path, aspect: 1);
    }
    final resolved = await LocalMediaPathResolver.resolveLocalPath(path);
    if (resolved == null) return null;
    final file = File(resolved);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final shouldResize =
        decoded.width > _issuerLogoMaxDimension ||
        decoded.height > _issuerLogoMaxDimension;
    final output = shouldResize
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height
                ? _issuerLogoMaxDimension
                : null,
            height: decoded.height > decoded.width
                ? _issuerLogoMaxDimension
                : null,
            interpolation: img.Interpolation.average,
          )
        : decoded;
    final pngBytes = img.encodePng(output);
    return _IssuerLogo(
      src: 'data:image/png;base64,${base64Encode(pngBytes)}',
      aspect: output.width / output.height,
    );
  }

  /// Fração (0–1) formatada como porcentagem para CSS inline.
  static String _pct(double frac) => '${(frac * 100).toStringAsFixed(2)}%';

  /// Toda foto do relatório começa com `<img data-sf-photo ` (atributo sem
  /// valor). [finalizeDocument] troca cada ocorrência por `data-sf-photo="N"`
  /// (0-based, ordem do documento) — índice usado pelo visualizador nativo.
  /// Texto livre chega escapado (`&lt;img`), então não colide com o marcador.
  static final _photoImgMarker = RegExp(r'<img data-sf-photo(?=[\s>])');

  /// Numera as fotos marcadas na ordem do documento.
  static String indexReportPhotos(String html) {
    var index = 0;
    return html.replaceAllMapped(
      _photoImgMarker,
      (_) => '<img data-sf-photo="${index++}"',
    );
  }

  static final _mainInnerPattern = RegExp(
    r'<main\b[^>]*>([\s\S]*?)</main>',
    caseSensitive: false,
  );

  /// Corpo interno de `<main>` para capítulos de relatório combinado.
  /// Não numera fotos nem injeta galeria — isso fica no documento pai.
  static String extractMainFragment(String html) {
    final match = _mainInnerPattern.firstMatch(html);
    final inner = match?.group(1) ?? html;
    return stripUnresolvedPlaceholders(inner).trim();
  }

  /// [asFragment] devolve só o miolo de `<main>`; senão finaliza o documento.
  static String completeRender(String html, {bool asFragment = false}) {
    if (asFragment) return extractMainFragment(html);
    return finalizeDocument(html);
  }

  /// Etapa final comum dos renderers: remove tokens remanescentes e numera
  /// as fotos do relatório.
  static String finalizeDocument(String html) {
    final doc = indexReportPhotos(stripUnresolvedPlaceholders(html));
    return ReportExportGallery.inject(doc);
  }

  /// Link clicável «Ponto registrado no mapa» para ficha técnica.
  static String mapLocationAnchor(double lat, double lng) {
    return ReportMapLinks.anchorHtml(lat, lng);
  }

  static double? readCoordinate(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.trim());
    return null;
  }

  static Uint8List? _compressImage(
    Uint8List bytes, {
    required int maxDimension,
    required int jpegQuality,
  }) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;

    final shouldResize =
        decoded.width > maxDimension || decoded.height > maxDimension;
    final output = shouldResize
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height ? maxDimension : null,
            height: decoded.height > decoded.width ? maxDimension : null,
            interpolation: img.Interpolation.average,
          )
        : decoded;

    return Uint8List.fromList(img.encodeJpg(output, quality: jpegQuality));
  }

  static String _mimeFromPath(String path) {
    final ext = path.split('.').last.toLowerCase();
    if (ext == 'png') return 'image/png';
    if (ext == 'webp') return 'image/webp';
    return 'image/jpeg';
  }

  /// Formata DateTime para dd/MM/yyyy.
  static String formatDate(DateTime? dt) {
    if (dt == null) return '';
    return DateFormat('dd/MM/yyyy', 'pt_BR').format(dt);
  }

  /// Formata DateTime para dd/MM/yyyy HH:mm.
  static String formatDateTime(DateTime? dt) {
    if (dt == null) return '';
    return DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(dt);
  }

  /// Formata DateTime para HH:mm (hora apenas).
  static String formatTime(DateTime? dt) {
    if (dt == null) return '';
    return DateFormat('HH:mm', 'pt_BR').format(dt);
  }

  /// Formata double para 1 casa decimal (ex: 12.5 -> "12,5").
  static String formatHectares(double? value) {
    if (value == null) return '';
    return NumberFormat('#,##0.0', 'pt_BR').format(value);
  }

  static const _knownKeyLabels = {
    'estadio': 'Estádio',
    'estadio_fenologico': 'Estádio fenológico',
    'altura': 'Altura',
    'pressao': 'Pressão',
    'observacao': 'Observação',
    'observacoes': 'Observações',
    'severidade': 'Severidade',
    'incidencia': 'Incidência',
    'populacao': 'População',
    'umidade': 'Umidade',
    'area': 'Área',
  };

  static const _unitSuffixes = {
    'cm': 'cm',
    'mm': 'mm',
    'm': 'm',
    'ha': 'ha',
    'pct': '%',
    'kg': 'kg',
  };

  /// Converte chave técnica (`altura_cm`, `incidencia_pct`) em rótulo legível
  /// (`Altura (cm)`, `Incidência (%)`). Não escapa HTML.
  /// Barra de nível em segmentos: [filled] de [total] acesos, na cor [cor]
  /// (`verde`, `amarelo`, `laranja`, `vermelho`). [rotulo] vira texto acessível.
  static String nivelBar({
    required int filled,
    required int total,
    required String cor,
    String rotulo = '',
  }) {
    final segs = List.generate(
      total,
      (i) => '<span class="sf-bar-seg${i < filled ? ' on' : ''}"></span>',
    ).join();
    final aria = rotulo.isEmpty
        ? ''
        : ' role="img" aria-label="${escapeHtml(rotulo)}"';
    return '<span class="sf-bar sf-bar-$cor"$aria>$segs</span>';
  }

  /// Cor do nível de intensidade 0–3 (verde, amarelo, laranja, vermelho).
  static String corIntensidade(int nivel) => switch (nivel) {
    <= 0 => 'verde',
    1 => 'amarelo',
    2 => 'laranja',
    _ => 'vermelho',
  };

  static String humanizeKey(String key) {
    final normalized = key.trim().toLowerCase();
    if (normalized.isEmpty) return key.trim();
    final known = _knownKeyLabels[normalized];
    if (known != null) return known;

    final parts = normalized
        .split(RegExp(r'[_\s]+'))
        .where((part) => part.isNotEmpty)
        .toList();
    String? unit;
    if (parts.length > 1 && _unitSuffixes.containsKey(parts.last)) {
      unit = _unitSuffixes[parts.removeLast()];
    }
    final baseKey = parts.join('_');
    var base = _knownKeyLabels[baseKey] ?? parts.join(' ');
    if (base.isNotEmpty) base = base[0].toUpperCase() + base.substring(1);
    return unit == null ? base : '$base ($unit)';
  }

  /// Retorna os primeiros 8 caracteres de um UUID.
  static String shortId(String id) {
    if (id.length < 8) return id;
    return id.substring(0, 8).toUpperCase();
  }

  /// Escapa caracteres HTML para evitar XSS nos dados injetados.
  static String escapeHtml(String? text) {
    if (text == null) return '';
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#x27;');
  }

  /// Formata data atual para exibição no footer.
  static String geradoEm() {
    return DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR').format(DateTime.now());
  }
}

class _IssuerLogo {
  const _IssuerLogo({required this.src, required this.aspect});

  final String src;
  final double aspect;
}

class _HandlebarsBlock {
  const _HandlebarsBlock({
    required this.elseStart,
    required this.elseEnd,
    required this.closeStart,
    required this.closeEnd,
  });

  final int? elseStart;
  final int? elseEnd;
  final int closeStart;
  final int closeEnd;
}
