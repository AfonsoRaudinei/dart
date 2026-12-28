import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/session/local_session_identity.dart';
import '../../../core/utils/app_logger.dart';
import '../domain/settings_models.dart';

/// Chamadas de nuvem da marca do relatório, separadas para os testes
/// controlarem falha de rede e ordem de chegada.
class ReportBrandingRemote {
  const ReportBrandingRemote();

  static const _bucket = 'report-branding';

  SupabaseClient get _client => Supabase.instance.client;

  String? get userId => _client.auth.currentUser?.id;

  Future<Map<String, dynamic>?> fetch(String userId) => _client
      .from('perfis')
      .select('report_brand_name, report_logo_url')
      .eq('id', userId)
      .maybeSingle();

  Future<void> update(String userId, Map<String, dynamic> values) async {
    await _client
        .from('perfis')
        .update({
          ...values,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', userId);
  }

  Future<String> uploadLogo(String localPath, String userId) async {
    final isPng = localPath.toLowerCase().endsWith('.png');
    final fileName =
        '${DateTime.now().millisecondsSinceEpoch}.${isPng ? 'png' : 'jpg'}';
    final storagePath = '$userId/$fileName';

    await _client.storage
        .from(_bucket)
        .upload(
          storagePath,
          File(localPath),
          fileOptions: FileOptions(
            cacheControl: '3600',
            upsert: true,
            contentType: isPng ? 'image/png' : 'image/jpeg',
          ),
        );

    return _client.storage.from(_bucket).getPublicUrl(storagePath);
  }
}

class SettingsRepository {
  final SharedPreferences _prefs;
  final Future<Uint8List?> Function(String url)? downloadBytes;
  final ReportBrandingRemote _remote;

  /// Sobe a cada salvamento do usuário. Uma operação de rede que começou antes
  /// compara o valor e desiste de gravar o que ficou velho.
  int _brandingRevision = 0;
  Future<ReportBrandingState>? _lastPush;

  /// Pasta de documentos atual. Só é consultada quando o logo salvo não está
  /// mais no caminho gravado.
  String? _documentsDir;

  SettingsRepository(
    this._prefs, {
    this.downloadBytes,
    ReportBrandingRemote remote = const ReportBrandingRemote(),
  }) : _remote = remote {
    // Adianta a busca para a primeira leitura síncrona já achar o arquivo.
    if (_logoMayHaveMoved) unawaited(_loadDocumentsDir());
  }

  static const _keyProfileImage = 'profile_image_path';
  static const _keyUseAsAppIcon = 'profile_use_as_icon';
  static const _keyReportBrandName = 'report_brand_name';
  static const _keyReportLogoPath = 'report_logo_path';
  static const _keyReportLogoRemoteUrl = 'report_logo_remote_url';
  static const _keyReportLogoUploadedAt = 'report_logo_uploaded_at';
  static const _keyReportLogoSyncStatus = 'report_logo_sync_status';
  static const _keyReportLogoUserId = 'report_logo_user_id';
  static const _pendingSync = 'pending_sync';
  static const _synced = 'synced';
  static const reportLogoMaxBytes = 2 * 1024 * 1024;
  static const reportLogoMinSideRecommended = 128;
  // Theme keys
  static const _keyTheme = 'app_theme_mode'; // 'green', 'blue', 'black'

  ProfileState loadProfile() {
    final path = _prefs.getString(_keyProfileImage);
    final useAsIcon = _prefs.getBool(_keyUseAsAppIcon) ?? false;
    return ProfileState(imagePath: path, useAsAppIcon: useAsIcon);
  }

  Future<void> saveProfile(ProfileState profile) async {
    if (profile.imagePath != null) {
      await _prefs.setString(_keyProfileImage, profile.imagePath!);
    } else {
      await _prefs.remove(_keyProfileImage);
    }
    await _prefs.setBool(_keyUseAsAppIcon, profile.useAsAppIcon);
  }

  ReportBrandingState loadReportBranding() {
    final storedUserId = _prefs.getString(_keyReportLogoUserId)?.trim();
    if (_belongsToAnotherUser(storedUserId) ||
        _legacyUntrustedForActiveUser(storedUserId)) {
      return const ReportBrandingState();
    }

    final storedPath = _prefs.getString(_keyReportLogoPath)?.trim();
    final storedRemote = _prefs.getString(_keyReportLogoRemoteUrl)?.trim();
    final uploadedRaw = _prefs.getString(_keyReportLogoUploadedAt);
    final isRemotePath = storedPath != null && storedPath.startsWith('http');
    final localPath =
        (!isRemotePath && storedPath != null && storedPath.isNotEmpty)
        ? _anchorLogoPath(storedPath)
        : null;
    final remoteUrl = (storedRemote != null && storedRemote.isNotEmpty)
        ? storedRemote
        : (isRemotePath ? storedPath : null);

    return ReportBrandingState(
      brandName: _prefs.getString(_keyReportBrandName),
      logoPath: localPath,
      localPath: localPath,
      remoteUrl: remoteUrl,
      uploadedAt: uploadedRaw == null || uploadedRaw.isEmpty
          ? null
          : DateTime.tryParse(uploadedRaw)?.toLocal(),
      syncStatus: _prefs.getString(_keyReportLogoSyncStatus),
      userId: storedUserId,
    );
  }

  /// Grava a marca no aparelho. Não espera a rede e não troca o path local
  /// pela URL pública.
  Future<ReportBrandingState> saveReportBranding(ReportBrandingState branding) {
    _brandingRevision++;
    return _writeReportBranding(branding);
  }

  Future<ReportBrandingState> _writeReportBranding(
    ReportBrandingState branding,
  ) async {
    // Sem `await` entre as chaves: outra gravação não se intercala.
    final writes = <Future<bool>>[];
    void put(String key, String? value) {
      writes.add(
        value != null && value.isNotEmpty
            ? _prefs.setString(key, value)
            : _prefs.remove(key),
      );
    }

    put(_keyReportBrandName, branding.brandName?.trim());

    final localPath = _localLogoPath(branding);
    put(_keyReportLogoPath, localPath);

    final remoteUrl = branding.remoteUrl?.trim();
    if ((remoteUrl != null && remoteUrl.isNotEmpty) || localPath == null) {
      put(_keyReportLogoRemoteUrl, remoteUrl);
    }

    put(
      _keyReportLogoUploadedAt,
      localPath == null
          ? null
          : (branding.uploadedAt ?? DateTime.now()).toUtc().toIso8601String(),
    );

    final activeUserId = LocalSessionIdentity.resolveUserId().trim();
    final incomingUserId = branding.userId?.trim() ?? '';
    final userId = activeUserId.isNotEmpty ? activeUserId : incomingUserId;
    if (userId.isNotEmpty) put(_keyReportLogoUserId, userId);

    put(
      _keyReportLogoSyncStatus,
      branding.syncStatus ??
          (localPath == null && (remoteUrl == null || remoteUrl.isEmpty)
              ? null
              : _pendingSync),
    );

    await Future.wait(writes);
    return loadReportBranding();
  }

  /// Envia o que está pendente no aparelho. Os envios entram em fila, então um
  /// envio antigo nunca chega à nuvem depois de um mais novo.
  Future<ReportBrandingState> syncReportBrandingRemote() {
    final previous = _lastPush;
    final next = previous == null
        ? _pushPendingBranding()
        : previous.then((_) => _pushPendingBranding());
    _lastPush = next;
    return next;
  }

  Future<ReportBrandingState> _pushPendingBranding() async {
    try {
      if (_logoMayHaveMoved) await _loadDocumentsDir();
      final userId = _remote.userId;
      if (userId == null || !_hasPendingBranding(userId)) {
        return loadReportBranding();
      }

      final revision = _brandingRevision;
      bool superseded() =>
          revision != _brandingRevision || _remote.userId != userId;

      final branding = loadReportBranding();
      final localPath = _localLogoPath(branding);
      final localFile = _existingLocalFile(localPath);
      var logoUrl = branding.remoteUrl?.trim();
      if (localFile != null) {
        logoUrl = await _remote.uploadLogo(localFile, userId);
        if (superseded()) return loadReportBranding();
      }
      final hasUrl = logoUrl != null && logoUrl.isNotEmpty;
      // Arquivo sumiu e não há URL: não dá para saber o que a nuvem guarda.
      final lostLocalFile = localPath != null && localFile == null && !hasUrl;

      await _remote.update(userId, {
        'report_brand_name': branding.brandName?.trim(),
        if (!lostLocalFile) 'report_logo_url': hasUrl ? logoUrl : null,
      });
      if (superseded()) return loadReportBranding();

      // Relê: o restore pode ter baixado o arquivo durante o envio.
      return await _writeReportBranding(
        loadReportBranding().copyWith(remoteUrl: logoUrl, syncStatus: _synced),
      );
    } catch (e) {
      AppLogger.warning(
        'Marca de relatório salva localmente. Sync pendente.',
        tag: 'Settings',
        error: e,
      );
      return loadReportBranding();
    }
  }

  Future<ReportBrandingState?> loadRemoteReportBranding() async {
    try {
      if (_logoMayHaveMoved) await _loadDocumentsDir();
      final userId = _remote.userId;
      if (userId == null) return null;
      // O que ainda não subiu vale mais que a nuvem.
      if (_hasPendingBranding(userId)) return loadReportBranding();

      final revision = _brandingRevision;
      bool superseded() =>
          revision != _brandingRevision || _remote.userId != userId;

      final row = await _remote.fetch(userId);
      if (row == null) return null;
      if (superseded()) return loadReportBranding();

      final remoteUrl = (row['report_logo_url'] as String?)?.trim();
      final brandName = (row['report_brand_name'] as String?)?.trim();
      final current = loadReportBranding();
      final storedUserId = current.userId?.trim() ?? '';
      if (_belongsToAnotherUser(storedUserId) || storedUserId.isEmpty) {
        String? downloaded;
        if (remoteUrl != null && remoteUrl.isNotEmpty) {
          downloaded = await downloadReportLogo(remoteUrl, userId);
          if (superseded()) return loadReportBranding();
        }
        return await _writeReportBranding(
          ReportBrandingState(
            brandName: brandName,
            logoPath: downloaded,
            localPath: downloaded,
            remoteUrl: remoteUrl,
            uploadedAt: downloaded == null ? null : DateTime.now(),
            syncStatus: _synced,
            userId: userId,
          ),
        );
      }
      final localFile = _existingLocalFile(current.logoPath);

      if (localFile != null) {
        final kept = current.copyWith(
          brandName: (brandName != null && brandName.isNotEmpty)
              ? brandName
              : current.brandName,
          remoteUrl: (remoteUrl != null && remoteUrl.isNotEmpty)
              ? remoteUrl
              : current.remoteUrl,
          userId: userId,
        );
        return await _writeReportBranding(kept);
      }

      if (remoteUrl != null && remoteUrl.isNotEmpty) {
        final downloaded = await downloadReportLogo(remoteUrl, userId);
        if (superseded()) return loadReportBranding();
        if (downloaded != null) {
          final restored = ReportBrandingState(
            brandName: brandName,
            logoPath: downloaded,
            localPath: downloaded,
            remoteUrl: remoteUrl,
            uploadedAt: DateTime.now(),
            syncStatus: _synced,
            userId: userId,
          );
          return await _writeReportBranding(restored);
        }
      }

      final fallback = loadReportBranding().copyWith(
        brandName: brandName,
        remoteUrl: remoteUrl,
        syncStatus: _synced,
        userId: userId,
      );
      return await _writeReportBranding(fallback);
    } catch (e) {
      AppLogger.warning(
        'Falha ao carregar marca remota de relatório',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  Future<String?> downloadReportLogo(String remoteUrl, String userId) async {
    try {
      final bytes = downloadBytes != null
          ? await downloadBytes!(remoteUrl)
          : await _httpDownload(remoteUrl);
      if (bytes == null || bytes.isEmpty) return null;
      if (bytes.lengthInBytes > reportLogoMaxBytes) return null;

      final ext = _extensionFromUrl(remoteUrl);
      final appDir = await getApplicationDocumentsDirectory();
      final fileName =
          'report_logo_${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final file = File('${appDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (e) {
      AppLogger.warning(
        'Não deu para baixar o logo salvo na nuvem.',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  /// Restore local quando só existe URL remota (aparelho novo / prefs legado).
  Future<ReportBrandingState> restoreLocalLogoIfNeeded() async {
    final storedUserId = _prefs.getString(_keyReportLogoUserId)?.trim();
    if (_legacyUntrustedForActiveUser(storedUserId) ||
        _belongsToAnotherUser(storedUserId)) {
      return loadReportBranding();
    }

    if (_logoMayHaveMoved) await _loadDocumentsDir();
    final current = loadReportBranding();
    if (_existingLocalFile(current.logoPath) != null) return current;

    final remoteUrl = current.remoteUrl?.trim();
    if (remoteUrl == null || remoteUrl.isEmpty) return current;

    final userId = (current.userId ?? LocalSessionIdentity.resolveUserId())
        .trim();
    final revision = _brandingRevision;
    final downloaded = await downloadReportLogo(
      remoteUrl,
      userId.isEmpty ? 'local' : userId,
    );
    final latest = loadReportBranding();
    if (downloaded == null ||
        revision != _brandingRevision ||
        latest.remoteUrl?.trim() != remoteUrl) {
      return latest;
    }

    return _writeReportBranding(
      latest.copyWith(
        logoPath: downloaded,
        localPath: downloaded,
        uploadedAt: latest.uploadedAt ?? DateTime.now(),
        syncStatus: latest.syncStatus == _pendingSync ? _pendingSync : _synced,
      ),
    );
  }

  String loadTheme() {
    return _prefs.getString(_keyTheme) ?? 'green';
  }

  Future<void> saveTheme(String theme) async {
    await _prefs.setString(_keyTheme, theme);
  }

  Future<String?> pickAndSaveImage(ImageSource source) async {
    final picked = await _pickImage(source);
    if (picked == null) return null;
    return _copyPickedImage(picked, prefix: 'profile_pic', forceJpg: true);
  }

  Future<ReportLogoPickResult> pickAndSaveReportLogo(ImageSource source) async {
    final picked = await _pickImage(source);
    if (picked == null) return const ReportLogoPickResult();

    final validation = await validateReportLogoFile(picked.path);
    if (validation.error != null) {
      return ReportLogoPickResult(error: validation.error);
    }

    final saved = await _copyPickedImage(
      picked,
      prefix: 'report_logo',
      forceJpg: false,
    );
    return ReportLogoPickResult(path: saved, warning: validation.warning);
  }

  /// Valida png/jpg, tamanho máximo e dimensão mínima recomendada.
  static Future<ReportLogoPickResult> validateReportLogoFile(
    String path,
  ) async {
    final ext = _fileExtension(path);
    if (ext != 'png' && ext != 'jpg' && ext != 'jpeg') {
      return const ReportLogoPickResult(error: 'Use um logo em PNG ou JPG.');
    }

    final file = File(path);
    if (!await file.exists()) {
      return const ReportLogoPickResult(
        error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
      );
    }

    final size = await file.length();
    if (size > reportLogoMaxBytes) {
      return const ReportLogoPickResult(
        error: 'O logo precisa ter no máximo 2 MB. Escolha um arquivo menor.',
      );
    }

    try {
      final decoded = img.decodeImage(await file.readAsBytes());
      if (decoded == null) {
        return const ReportLogoPickResult(
          error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
        );
      }
      final minSide = decoded.width < decoded.height
          ? decoded.width
          : decoded.height;
      if (minSide < reportLogoMinSideRecommended) {
        return const ReportLogoPickResult(
          warning:
              'Esse logo é pequeno. Prefira uma imagem com pelo menos 128 px de lado.',
        );
      }
    } catch (_) {
      return const ReportLogoPickResult(
        error: 'Não deu para ler essa imagem. Escolha outro arquivo.',
      );
    }

    return const ReportLogoPickResult();
  }

  Future<XFile?> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    return picker.pickImage(source: source);
  }

  Future<String> _copyPickedImage(
    XFile pickedFile, {
    required String prefix,
    required bool forceJpg,
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final ext = forceJpg ? 'jpg' : _normalizedLogoExtension(pickedFile.path);
    final fileName = '${prefix}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    final savedImage = await File(
      pickedFile.path,
    ).copy('${appDir.path}/$fileName');
    return savedImage.path;
  }

  Future<String?> syncProfilePhoto(String localPath) async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return null;

      final ext = localPath.contains('.') ? localPath.split('.').last : 'jpg';
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
      final storagePath = '${user.id}/$fileName';

      await client.storage
          .from('avatars')
          .upload(
            storagePath,
            File(localPath),
            fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
          );

      final publicUrl = client.storage
          .from('avatars')
          .getPublicUrl(storagePath);

      await client
          .from('perfis')
          .update({
            'photo_url': publicUrl,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', user.id);

      return publicUrl;
    } catch (e) {
      AppLogger.warning(
        'Erro ao sincronizar foto de perfil',
        tag: 'Settings',
        error: e,
      );
      return null;
    }
  }

  Future<Uint8List?> _httpDownload(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https') return null;
    final response = await http.get(uri);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return response.bodyBytes;
  }

  bool _hasPendingBranding(String userId) {
    final current = loadReportBranding();
    return current.syncStatus == _pendingSync && current.userId == userId;
  }

  String? _localLogoPath(ReportBrandingState branding) {
    final path = (branding.localPath ?? branding.logoPath)?.trim();
    if (path == null || path.isEmpty || path.startsWith('http')) return null;
    return path;
  }

  bool _belongsToAnotherUser(String? storedUserId) {
    final stored = storedUserId?.trim() ?? '';
    if (stored.isEmpty) return false;
    final active = LocalSessionIdentity.resolveUserId().trim();
    return active.isNotEmpty && active != stored;
  }

  /// Prefs da main gravavam o logo sem `user_id`. Com sessão ativa, esse
  /// arquivo não pode ser reaproveitado nem carimbado na conta atual.
  bool _legacyUntrustedForActiveUser(String? storedUserId) {
    final stored = storedUserId?.trim() ?? '';
    if (stored.isNotEmpty) return false;
    final active = LocalSessionIdentity.resolveUserId().trim();
    if (active.isEmpty) return false;
    final path = _prefs.getString(_keyReportLogoPath)?.trim() ?? '';
    final remote = _prefs.getString(_keyReportLogoRemoteUrl)?.trim() ?? '';
    final brand = _prefs.getString(_keyReportBrandName)?.trim() ?? '';
    return path.isNotEmpty || remote.isNotEmpty || brand.isNotEmpty;
  }

  String? _existingLocalFile(String? path) {
    final local = path?.trim();
    if (local == null || local.isEmpty || local.startsWith('http')) return null;
    return File(local).existsSync() ? local : null;
  }

  /// O iOS troca o UUID do contêiner na atualização: o caminho absoluto salvo
  /// deixa de existir, mas o arquivo segue na pasta de documentos atual.
  bool get _logoMayHaveMoved {
    if (_documentsDir != null) return false;
    final stored = _prefs.getString(_keyReportLogoPath)?.trim() ?? '';
    return stored.isNotEmpty &&
        !stored.startsWith('http') &&
        !File(stored).existsSync();
  }

  Future<void> _loadDocumentsDir() async {
    try {
      _documentsDir = (await getApplicationDocumentsDirectory()).path;
    } catch (e) {
      AppLogger.warning(
        'Não deu para abrir a pasta do logo salvo.',
        tag: 'Settings',
        error: e,
      );
    }
  }

  String _anchorLogoPath(String stored) {
    final dir = _documentsDir;
    if (dir == null || File(stored).existsSync()) return stored;
    final moved = File('$dir/${stored.split('/').last}');
    return moved.existsSync() ? moved.path : stored;
  }

  static String _fileExtension(String path) {
    final name = path.split('/').last;
    if (!name.contains('.')) return '';
    return name.split('.').last.toLowerCase();
  }

  static String _normalizedLogoExtension(String path) {
    final ext = _fileExtension(path);
    if (ext == 'png') return 'png';
    return 'jpg';
  }

  static String _extensionFromUrl(String url) {
    final path = Uri.tryParse(url)?.path ?? url;
    final ext = _fileExtension(path);
    if (ext == 'png') return 'png';
    return 'jpg';
  }

  // Future methods for storage usage
  Future<Map<String, String>> getStorageUsage() async {
    // Placeholder - real implementation would measure directories
    final appDir = await getApplicationDocumentsDirectory();
    final tempDir = await getTemporaryDirectory();

    // Simple recursive size calc
    int dataSize = await _getDirSize(appDir);
    int cacheSize = await _getDirSize(tempDir);

    return {
      'mapas': '0 MB', // Placeholder for now or check flutter_map cache
      'dados': _formatSize(dataSize),
      'cache': _formatSize(cacheSize),
    };
  }

  /// Só o diretório temporário. Mapas em Documents/offline_tiles ficam até exclusão manual.
  Future<void> clearCache() async {
    final tempDir = await getTemporaryDirectory();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  }

  Future<int> _getDirSize(Directory dir) async {
    int total = 0;
    try {
      if (await dir.exists()) {
        await for (var entity in dir.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entity is File) {
            total += await entity.length();
          }
        }
      }
    } catch (e) {
      AppLogger.warning(
        'Erro ao calcular espaço usado em disco',
        tag: 'Settings',
        error: e,
      );
    }
    return total;
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
