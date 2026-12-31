import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../core/utils/app_logger.dart';
import '../domain/settings_models.dart';
import 'settings_repository.dart';

/// Aparelho reinstalado: a pasta Documents trocou de UUID e o path salvo
/// do logo (absoluto) ficou velho, mas o arquivo continua lá com o mesmo
/// nome. Sem relocalizar, o logo do emissor some de vez dos relatórios
/// (HTML, PDF e capa do PPT), mesmo com o arquivo original intacto no
/// aparelho — ao contrário da faixa do topo e do rodapé, que já se
/// recuperam sozinhas (`relocateReportBannerFiles` /
/// `relocateReportFooterBannerFiles`).
Future<ReportBrandingState> relocateReportLogoFiles(
  SettingsRepository repository,
) async {
  final current = repository.loadReportBranding();
  if (!current.hasCustomLogo) return current;
  final path = current.logoPath?.trim();
  if (path != null && path.isNotEmpty && File(path).existsSync()) {
    return current;
  }
  try {
    final name = path?.split('/').last;
    if (name == null || name.isEmpty) return current;
    final appDir = await getApplicationDocumentsDirectory();
    final candidate = File('${appDir.path}/$name');
    if (!candidate.existsSync()) return current;
    return repository.saveReportBranding(
      current.copyWith(logoPath: candidate.path, localPath: candidate.path),
    );
  } catch (e) {
    AppLogger.warning(
      'Não deu para reencontrar o logo no aparelho.',
      tag: 'Settings',
      error: e,
    );
    return current;
  }
}
