import 'dart:io' show Platform;

import 'package:in_app_review/in_app_review.dart';

import '../constants/app_version.dart';
import '../infra/preferences_service.dart';
import '../utils/app_logger.dart';
import 'app_store_review.dart';

/// Contador de visitas concluídas no aparelho, sem user_id.
/// A cota do SKStoreReviewController é do iPhone / Apple ID.
const appStoreReviewCompletedVisitsKey = 'app_store_review_completed_visits';

/// Versão de marketing em que o pedido já foi enviado neste aparelho.
const appStoreReviewRequestedVersionKey = 'app_store_review_requested_version';

/// Última tentativa nativa de avaliação, ISO-8601 UTC.
const appStoreReviewLastAttemptAtKey = 'app_store_review_last_attempt_at';

/// Pede avaliação na App Store no iOS depois de duas visitas concluídas.
class AppStoreReviewPrompt {
  AppStoreReviewPrompt({
    required PreferencesService preferences,
    String installedVersion = kAppVersion,
    bool? isIos,
    Future<bool> Function()? isAvailable,
    Future<void> Function()? requestReview,
    Future<void> Function(Duration)? delay,
  }) : _preferences = preferences,
       _installedVersion = installedVersion,
       _isIos = isIos ?? Platform.isIOS,
       _isAvailable = isAvailable ?? InAppReview.instance.isAvailable,
       _requestReview = requestReview ?? InAppReview.instance.requestReview,
       _delay = delay ?? ((duration) => Future<void>.delayed(duration));

  final PreferencesService _preferences;
  final String _installedVersion;
  final bool _isIos;
  final Future<bool> Function() _isAvailable;
  final Future<void> Function() _requestReview;
  final Future<void> Function(Duration) _delay;

  Future<void> noteVisitCompleted() async {
    if (!_isIos) return;

    final completed =
        (_preferences.getInt(appStoreReviewCompletedVisitsKey) ?? 0) + 1;
    await _preferences.setInt(appStoreReviewCompletedVisitsKey, completed);

    if (!shouldRequestAppStoreReview(
      completedVisits: completed,
      installedVersion: _installedVersion,
      requestedVersion: _preferences.getString(
        appStoreReviewRequestedVersionKey,
      ),
    )) {
      return;
    }

    await _preferences.setString(
      appStoreReviewLastAttemptAtKey,
      DateTime.now().toUtc().toIso8601String(),
    );

    try {
      await _delay(const Duration(seconds: 2));
      if (await _isAvailable() == false) return;
      await _requestReview();
      await _preferences.setString(
        appStoreReviewRequestedVersionKey,
        marketingVersion(_installedVersion),
      );
    } catch (error) {
      AppLogger.warning(
        'Pedido de avaliação na App Store não foi enviado',
        tag: 'AppStoreReview',
        error: error,
      );
    }
  }
}
