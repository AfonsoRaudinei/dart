import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/app_logger.dart';
import '../utils/local_media_path_resolver.dart';

/// Acesso ao arquivo de foto, injetável nos testes.
abstract class OccurrencePhotoObjectStore {
  Future<void> upload(String objectPath, Uint8List bytes, String contentType);

  Future<Uint8List> download(String objectPath);
}

/// Bucket privado `occurrence-photos`. ADR-070.
class SupabaseOccurrencePhotoObjectStore implements OccurrencePhotoObjectStore {
  SupabaseOccurrencePhotoObjectStore(this._client);

  final SupabaseClient _client;

  static const bucket = 'occurrence-photos';

  /// Foto pesa mais que o limite padrão da rede.
  static const transferTimeout = Duration(seconds: 45);

  @override
  Future<void> upload(String objectPath, Uint8List bytes, String contentType) {
    return _client.storage
        .from(bucket)
        .uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
          retryAttempts: 0,
        )
        .timeout(transferTimeout);
  }

  @override
  Future<Uint8List> download(String objectPath) {
    return _client.storage
        .from(bucket)
        .download(objectPath)
        .timeout(transferTimeout);
  }
}

/// Caminhos de foto gravados na ocorrência: galeria e depois a capa.
///
/// [fotosCategorias] aceita o texto do banco local ou o JSON do servidor.
/// A chave `_captions` guarda legendas e não é lista.
List<String> occurrenceStoredPhotoPaths(
  Object? photoPath,
  Object? fotosCategorias,
) {
  var gallery = fotosCategorias;
  if (gallery is String && gallery.trim().isNotEmpty) {
    try {
      gallery = jsonDecode(gallery);
    } catch (_) {
      gallery = null;
    }
  }
  final paths = <String>{};
  if (gallery is Map) {
    for (final entry in gallery.entries) {
      final value = entry.value;
      if (entry.key == '_captions' || value is! List) continue;
      for (final item in value) {
        final path = item.toString().trim();
        if (path.isNotEmpty) paths.add(path);
      }
    }
  }
  final cover = photoPath?.toString().trim() ?? '';
  if (cover.isNotEmpty) paths.add(cover);
  return paths.toList(growable: false);
}

/// Envia e baixa fotos sem mudar a ocorrência nem o `sync_status`.
class OccurrencePhotoRemote {
  OccurrencePhotoRemote(this._store);

  final OccurrencePhotoObjectStore _store;

  static const _tag = 'OccurrencePhoto';

  /// Falhas seguidas que encerram a rodada: sem rede ou sem o bucket, insistir
  /// em cada foto só atrasa a sincronização.
  static const maxConsecutiveFailures = 3;

  /// Chave `{dono}/{ocorrência}/{arquivo}`. Nulo quando o caminho é um
  /// endereço da internet ou o nome não é seguro.
  static String? objectPath(
    String ownerUserId,
    String occurrenceId,
    String storedPath,
  ) {
    final name = _fileName(storedPath);
    if (name == null || ownerUserId.isEmpty || occurrenceId.isEmpty) {
      return null;
    }
    return '$ownerUserId/$occurrenceId/$name';
  }

  /// `false` quando o arquivo não está neste aparelho. Erro do envio sobe.
  Future<bool> uploadIfLocal({
    required String objectPath,
    required String storedPath,
  }) async {
    final resolved = await LocalMediaPathResolver.resolveLocalPath(storedPath);
    if (resolved == null) return false;
    final file = File(resolved);
    if (!await file.exists()) return false;
    await _store.upload(
      objectPath,
      await file.readAsBytes(),
      _contentType(objectPath),
    );
    return true;
  }

  /// Baixa o que falta para `documents/media`. Devolve quantas chegaram agora.
  /// Não lança e não sobrescreve arquivo existente.
  Future<int> downloadMissing({
    required String ownerUserId,
    required String occurrenceId,
    required Iterable<String> storedPaths,
    Directory? documentsDirectory,
    void Function()? onFailure,
  }) async {
    var downloaded = 0;
    var failures = 0;
    for (final stored in storedPaths) {
      if (failures >= maxConsecutiveFailures) break;
      final key = objectPath(ownerUserId, occurrenceId, stored);
      if (key == null) continue;
      try {
        final docs =
            documentsDirectory ?? await getApplicationDocumentsDirectory();
        final target = File(
          p.join(
            docs.path,
            LocalMediaPathResolver.mediaSegment,
            p.basename(key),
          ),
        );
        if (await target.exists()) continue;
        final bytes = await _store.download(key);
        await target.parent.create(recursive: true);
        // Grava ao lado e renomeia: download cortado não vira foto quebrada.
        final partial = File('${target.path}.part');
        await partial.writeAsBytes(bytes, flush: true);
        await partial.rename(target.path);
        downloaded++;
        failures = 0;
      } catch (error) {
        failures++;
        onFailure?.call();
        AppLogger.warning(
          'Falha ao baixar foto da ocorrência $occurrenceId',
          tag: _tag,
          error: error,
        );
      }
    }
    return downloaded;
  }

  static String? _fileName(String storedPath) {
    final normalized = storedPath.trim().replaceAll(r'\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('http://') ||
        normalized.startsWith('https://')) {
      return null;
    }
    final name = p.posix.basename(normalized);
    if (name.isEmpty || name == '.' || name.contains('..')) return null;
    return name;
  }

  static String _contentType(String path) =>
      switch (p.extension(path).toLowerCase()) {
        '.png' => 'image/png',
        '.webp' => 'image/webp',
        '.heic' => 'image/heic',
        _ => 'image/jpeg',
      };
}

/// Download pelo cliente do app. Sem Supabase pronto, devolve zero.
Future<int> downloadOccurrencePhotos({
  required String ownerUserId,
  required String occurrenceId,
  required Iterable<String> storedPaths,
}) async {
  if (ownerUserId.isEmpty || storedPaths.isEmpty) return 0;
  try {
    final supabase = Supabase.instance;
    if (!supabase.isInitialized) return 0;
    return await OccurrencePhotoRemote(
      SupabaseOccurrencePhotoObjectStore(supabase.client),
    ).downloadMissing(
      ownerUserId: ownerUserId,
      occurrenceId: occurrenceId,
      storedPaths: storedPaths,
    );
  } catch (_) {
    return 0;
  }
}
