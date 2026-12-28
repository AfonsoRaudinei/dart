import 'package:url_launcher/url_launcher.dart';

import '../constants/external_links.dart';
import '../services/push_device_registrar.dart';
import '../utils/app_logger.dart';
import 'app_store_review_push_sync.dart';

/// Toque no push de avaliação: abre a ficha da App Store e registra a abertura.
Future<void> consumeReviewStoreTap({
  Future<bool> Function()? takeTap,
  Future<bool> Function(Uri uri)? launch,
  Future<void> Function()? markOpened,
}) async {
  final tapped = await (takeTap ?? takeReviewStoreTap)();
  if (!tapped) return;

  final uri = Uri.parse(ExternalLinks.appStoreWriteReview);
  try {
    await (launch ?? _launchExternal)(uri);
  } catch (error) {
    AppLogger.warning(
      'Não deu para abrir a avaliação na App Store',
      tag: 'ReviewStoreTap',
      error: error,
    );
  }
  await (markOpened ?? markStoreListingOpened)();
}

Future<bool> _launchExternal(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
