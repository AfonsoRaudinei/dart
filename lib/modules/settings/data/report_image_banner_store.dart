import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/app_logger.dart';
import 'report_banner_crop.dart';

/// Resultado do corte de uma arte (faixa do topo ou do rodapé): arquivo
/// cortado, original guardado para reajustar o corte, erro para a tela ou
/// aviso de nitidez.
class ReportImageBannerResult {
  final String? path;
  final String? sourcePath;
  final String? error;
  final String? warning;

  const ReportImageBannerResult({
    this.path,
    this.sourcePath,
    this.error,
    this.warning,
  });

  bool get cancelled => path == null && error == null;
}

/// Corta, sincroniza com o bucket e restaura a arte configurável de uma
/// faixa do relatório (topo ou rodapé). Extraído de [SettingsRepository]
/// para as duas faixas compartilharem a mesma lógica — e para o arquivo não
/// voltar a violar a REGRA 3 do `arch_check.sh` (limite de 900 linhas).
class ReportImageBannerStore {
  const ReportImageBannerStore({
    required this.bucket,
    required this.storagePathFor,
    required this.filePrefix,
    required this.aspectRatio,
    required this.recommendedWidth,
    required this.minSharpWidth,
    required this.maxBytes,
    this.downloadBytes,
  });

  final String bucket;
  final String Function(String userId) storagePathFor;
  final String filePrefix;
  final double aspectRatio;
  final int recommendedWidth;
  final int minSharpWidth;
  final int maxBytes;
  final Future<Uint8List?> Function(String url)? downloadBytes;

  /// Escolhe a arte em [source] e grava o corte centrado. Não mexe em
  /// preferências.
  Future<ReportImageBannerResult> pickAndSave(ImageSource source) async {
    final XFile? picked;
    try {
      // `imageQuality` faz o picker entregar JPEG (HEIC do iPhone incluso) e
      // `maxWidth` evita decodificar foto de 48 MP no aparelho.
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 4000,
        imageQuality: 95,
      );
    } catch (_) {
      return const ReportImageBannerResult(
        error: 'Não deu para abrir essa imagem. Tente novamente.',
      );
    }
    if (picked == null) return const ReportImageBannerResult();

    final appDir = await getApplicationDocumentsDirectory();
    final ext = _fileExtension(picked.path);
    final sourceFile = await File(
      picked.path,
    ).copy('${appDir.path}/${filePrefix}_src_'
        '${DateTime.now().millisecondsSinceEpoch}.$ext');
    final result = await createFromSource(sourceFile.path);
    if (result.path == null) {
      try {
        if (await sourceFile.exists()) await sourceFile.delete();
      } catch (_) {
        // Arquivo órfão em Documents não quebra o relatório.
      }
    }
    return result;
  }

  static String _fileExtension(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return 'jpg';
    return path.substring(dot + 1).toLowerCase();
  }

  /// Corta [sourcePath] na proporção [aspectRatio], na altura [focusY], e
  /// grava o JPEG resultante em Documents. Não mexe em preferências.
  Future<ReportImageBannerResult> createFromSource(
    String sourcePath, {
    double focusY = 0.5,
  }) async {
    const unreadable = ReportImageBannerResult(
      error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
    );
    final file = File(sourcePath);
    if (!await file.exists()) return unreadable;
    final ReportBannerCrop? crop;
    try {
      crop = await compute(
        cropReportBanner,
        ReportBannerCropRequest(
          await file.readAsBytes(),
          focusY: focusY,
          aspectRatio: aspectRatio,
          recommendedWidth: recommendedWidth,
        ),
      );
    } catch (_) {
      return unreadable;
    }
    if (crop == null) return unreadable;
    if (crop.jpeg.lengthInBytes > maxBytes) {
      return const ReportImageBannerResult(
        error: 'Essa arte ficou grande demais. Escolha outra imagem.',
      );
    }

    final appDir = await getApplicationDocumentsDirectory();
    final saved = File(
      '${appDir.path}/${filePrefix}_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await saved.writeAsBytes(crop.jpeg, flush: true);
    return ReportImageBannerResult(
      path: saved.path,
      sourcePath: sourcePath,
      warning: crop.sourceCropWidth < minSharpWidth
          ? 'Essa arte é pequena e pode ficar sem nitidez. Prefira '
                '$recommendedWidth px de largura ou mais.'
          : null,
    );
  }

  /// Envia a arte ao bucket (ou a remove, se o usuário voltou ao padrão).
  Future<void> syncRemote({
    required String? localArtPath,
    required bool hasCustomArt,
    required String userId,
  }) async {
    final storage = Supabase.instance.client.storage.from(bucket);
    final storagePath = storagePathFor(userId);
    final local = localArtPath?.trim();
    if (local != null && local.isNotEmpty && File(local).existsSync()) {
      await storage.upload(
        storagePath,
        File(local),
        fileOptions: const FileOptions(
          cacheControl: '60',
          upsert: true,
          contentType: 'image/jpeg',
        ),
      );
    } else if (!hasCustomArt) {
      await storage.remove([storagePath]);
    }
  }

  /// Baixa a arte salva na nuvem para um arquivo local novo. `null` se não
  /// houver nada salvo, o download falhar ou os bytes não forem imagem.
  Future<String?> downloadToLocal(String userId) async {
    try {
      final publicUrl = Supabase.instance.client.storage
          .from(bucket)
          .getPublicUrl(storagePathFor(userId));
      final url = '$publicUrl?v=${DateTime.now().millisecondsSinceEpoch}';
      final bytes = downloadBytes != null
          ? await downloadBytes!(url)
          : await _httpDownload(url);
      if (bytes == null || bytes.isEmpty) return null;
      if (bytes.lengthInBytes > maxBytes) return null;
      if (img.decodeImage(bytes) == null) return null;

      final appDir = await getApplicationDocumentsDirectory();
      final file = File(
        '${appDir.path}/${filePrefix}_${userId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (e) {
      AppLogger.warning(
        'Não deu para baixar a arte salva na nuvem.',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  /// O iOS pode trocar a pasta do app numa atualização: reencontra [path]
  /// pelo nome na pasta atual. `null` se não achar.
  String? relocate(String appDirPath, String? path) {
    if (path == null) return null;
    final name = path.split('/').last;
    if (name.isEmpty) return null;
    final candidate = File('$appDirPath/$name');
    return candidate.existsSync() ? candidate.path : null;
  }

  Future<Uint8List?> _httpDownload(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    final response = await http.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return response.bodyBytes;
  }
}
