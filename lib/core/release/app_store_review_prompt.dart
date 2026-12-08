import 'dart:io';

import 'package:in_app_review/in_app_review.dart';

import '../constants/app_version.dart';
import '../infra/preferences_service.dart';
import '../utils/app_logger.dart';
import 'app_store_review.dart';

const appStoreReviewCompletedVisitsKey = 'app_store_review_completed_visits';
const appStoreReviewRequestedVersionKey = 'app_store_review_requested_version';

/// Pedido de avaliação da App Store depois de uma visita concluída.
///
/// Só iOS. Usa a API do sistema, nunca um diálogo nosso de estrelas.
/// A versão gravada evita repetir se o sistema ficar calado.
class AppStoreReviewPrompt {
  const AppStoreReviewPrompt(this._preferences);

  final PreferencesService _preferences;

  Future<void> noteVisitCompleted() async {
    if (!Platform.isIOS) return;
    final next =
        (_preferences.getInt(appStoreReviewCompletedVisitsKey) ?? 0) + 1;
    await _preferences.setInt(appStoreReviewCompletedVisitsKey, next);
    if (!shouldRequestAppStoreReview(
      completedVisits: next,
      installedVersion: kAppVersion,
      requestedVersion: _preferences.getString(
        appStoreReviewRequestedVersionKey,
      ),
    )) {
      return;
    }
    try {
      await Future<void>.delayed(const Duration(seconds: 2));
      await _preferences.setString(
        appStoreReviewRequestedVersionKey,
        marketingVersion(kAppVersion),
      );
      await InAppReview.instance.requestReview();
    } catch (error) {
      AppLogger.warning(
        'Pedido de avaliação na App Store não foi enviado',
        tag: 'AppStoreReview',
        error: error,
      );
    }
  }
}
