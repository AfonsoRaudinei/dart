import 'dart:io' show Platform;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../infra/preferences_service.dart';
import '../session/local_session_identity.dart';
import '../utils/app_logger.dart';
import 'app_store_review_prompt.dart';

const _tag = 'AppStoreReviewPush';

/// Linha de upsert em `user_review_prompts`. Nunca inclui `last_push_sent_at`.
Map<String, Object?> reviewPromptUpsertRow({
  required String userId,
  required int completedVisits,
  String? lastNativeAttemptAt,
  String? storeListingOpenedAt,
  DateTime? updatedAt,
}) {
  final native = lastNativeAttemptAt?.trim() ?? '';
  final store = storeListingOpenedAt?.trim() ?? '';
  return {
    'user_id': userId,
    'completed_visits': completedVisits,
    if (native.isNotEmpty) 'last_native_attempt_at': native,
    if (store.isNotEmpty) 'store_listing_opened_at': store,
    'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
  };
}

/// Sobe visitas e tentativa nativa. Sem sessão ou fora do iOS, não faz nada.
Future<void> syncAppStoreReviewPrompt({
  PreferencesService? preferences,
  bool? isIos,
  String? userId,
  Future<void> Function(Map<String, Object?> row)? upsert,
}) async {
  if (!(isIos ?? Platform.isIOS)) return;
  final uid = (userId ?? LocalSessionIdentity.resolveUserId()).trim();
  if (uid.isEmpty) return;

  try {
    final prefs = preferences ?? await _loadPreferences();
    var lastAttempt =
        prefs.getString(appStoreReviewLastAttemptAtKey)?.trim() ?? '';
    final requested =
        prefs.getString(appStoreReviewRequestedVersionKey)?.trim() ?? '';
    if (requested.isNotEmpty && lastAttempt.isEmpty) {
      lastAttempt = DateTime.now().toUtc().toIso8601String();
      await prefs.setString(appStoreReviewLastAttemptAtKey, lastAttempt);
    }

    final row = reviewPromptUpsertRow(
      userId: uid,
      completedVisits: prefs.getInt(appStoreReviewCompletedVisitsKey) ?? 0,
      lastNativeAttemptAt: lastAttempt.isEmpty ? null : lastAttempt,
    );
    await (upsert ?? _upsertOwnRow)(row);
  } catch (error) {
    AppLogger.warning(
      'Não deu para sincronizar o pedido de avaliação',
      tag: _tag,
      error: error,
    );
  }
}

/// Marca que a ficha de avaliação da App Store foi aberta.
Future<void> markStoreListingOpened({
  PreferencesService? preferences,
  bool? isIos,
  String? userId,
  Future<void> Function(Map<String, Object?> row)? upsert,
}) async {
  if (!(isIos ?? Platform.isIOS)) return;
  final uid = (userId ?? LocalSessionIdentity.resolveUserId()).trim();
  if (uid.isEmpty) return;

  try {
    final prefs = preferences ?? await _loadPreferences();
    final visits = prefs.getInt(appStoreReviewCompletedVisitsKey) ?? 0;
    final lastAttempt = prefs.getString(appStoreReviewLastAttemptAtKey)?.trim();
    final row = reviewPromptUpsertRow(
      userId: uid,
      completedVisits: visits,
      lastNativeAttemptAt: lastAttempt,
      storeListingOpenedAt: DateTime.now().toUtc().toIso8601String(),
    );
    await (upsert ?? _upsertOwnRow)(row);
  } catch (error) {
    AppLogger.warning(
      'Não deu para registrar a abertura da avaliação',
      tag: _tag,
      error: error,
    );
  }
}

Future<PreferencesService> _loadPreferences() async {
  return PreferencesService(await SharedPreferences.getInstance());
}

Future<void> _upsertOwnRow(Map<String, Object?> row) async {
  await Supabase.instance.client.from('user_review_prompts').upsert(row);
}
