import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

import '../../domain/entities/feedback_impact.dart';
import '../../domain/entities/feedback_module.dart';
import '../../domain/entities/feedback_type.dart';

/// Textos, ícones e cores do fluxo. O tom da conversa muda com o tipo.
extension FeedbackTypeVisuals on FeedbackType {
  IconData get icon => switch (this) {
    FeedbackType.bug => Icons.bug_report_outlined,
    FeedbackType.suggestion => Icons.lightbulb_outline,
    FeedbackType.praise => Icons.favorite_border,
  };

  Color color(BuildContext context) => switch (this) {
    FeedbackType.bug => _red(context),
    FeedbackType.suggestion => context.premiumWarning,
    FeedbackType.praise => _green(context),
  };

  String get optionTitle => switch (this) {
    FeedbackType.bug => 'Algo deu errado',
    FeedbackType.suggestion => 'Tenho uma sugestão',
    FeedbackType.praise => 'Quero elogiar',
  };

  String get optionDescription => switch (this) {
    FeedbackType.bug => 'Erro, travamento ou dado incorreto',
    FeedbackType.suggestion => 'Uma ideia para facilitar seu dia',
    FeedbackType.praise => 'Algo que funcionou bem para você',
  };

  String get moduleQuestion => switch (this) {
    FeedbackType.bug => 'Onde aconteceu?',
    FeedbackType.suggestion => 'Onde podemos melhorar?',
    FeedbackType.praise => 'Do que você gostou?',
  };

  String get impactQuestion => switch (this) {
    FeedbackType.bug => 'Quanto isso atrapalha?',
    FeedbackType.suggestion => 'Quanto isso ajudaria?',
    FeedbackType.praise => 'Quanto isso ajuda você?',
  };

  String get messageQuestion => switch (this) {
    FeedbackType.bug => 'O que aconteceu?',
    FeedbackType.suggestion => 'Qual é a sua ideia?',
    FeedbackType.praise => 'Conte para a gente',
  };

  String get messageHint => switch (this) {
    FeedbackType.bug => 'Ex.: ao salvar uma visita, apareceu um erro...',
    FeedbackType.suggestion => 'Ex.: gostaria de filtrar por safra...',
    FeedbackType.praise => 'Ex.: desenhar os talhões ficou muito rápido...',
  };

  /// "Crítico" não faz sentido para um elogio.
  List<FeedbackImpact> get impactOptions => [
    for (final impact in FeedbackImpact.values)
      if (this != FeedbackType.praise || impact != FeedbackImpact.critical)
        impact,
  ];

  String impactDescription(FeedbackImpact impact) => switch ((this, impact)) {
    (FeedbackType.bug, FeedbackImpact.low) => 'Incomoda, mas dá para seguir',
    (FeedbackType.bug, FeedbackImpact.medium) => 'Atrapalha de vez em quando',
    (FeedbackType.bug, FeedbackImpact.high) => 'Atrapalha todo o trabalho',
    (FeedbackType.bug, FeedbackImpact.critical) => 'Não consigo trabalhar',
    (_, FeedbackImpact.low) => 'Um detalhe que faz diferença',
    (_, FeedbackImpact.medium) => 'Ajuda de vez em quando',
    (_, FeedbackImpact.high) => 'Ajuda no dia a dia',
    (_, FeedbackImpact.critical) => 'É essencial para o meu trabalho',
  };
}

extension FeedbackImpactVisuals on FeedbackImpact {
  IconData get icon => switch (this) {
    FeedbackImpact.low => Icons.signal_cellular_alt_1_bar,
    FeedbackImpact.medium => Icons.signal_cellular_alt_2_bar,
    FeedbackImpact.high => Icons.signal_cellular_alt,
    FeedbackImpact.critical => Icons.priority_high,
  };

  /// Semáforo só quando é problema; nos demais, "alto" é bom, não alerta.
  Color color(BuildContext context, FeedbackType type) {
    if (type != FeedbackType.bug) return type.color(context);
    return switch (this) {
      FeedbackImpact.low => _green(context),
      FeedbackImpact.medium => context.premiumWarning,
      FeedbackImpact.high || FeedbackImpact.critical => _red(context),
    };
  }
}

extension FeedbackModuleVisuals on FeedbackModule {
  IconData get icon => switch (this) {
    FeedbackModule.agenda => Icons.calendar_month_outlined,
    FeedbackModule.map => Icons.map_outlined,
    FeedbackModule.visits => Icons.route_outlined,
    FeedbackModule.consulting => Icons.groups_outlined,
    FeedbackModule.drawing => Icons.polyline_outlined,
    FeedbackModule.weather => Icons.cloud_outlined,
    FeedbackModule.wallet => Icons.account_balance_wallet_outlined,
    FeedbackModule.marketing => Icons.campaign_outlined,
    FeedbackModule.plans => Icons.workspace_premium_outlined,
    FeedbackModule.settingsLogin => Icons.settings_outlined,
    FeedbackModule.other => Icons.more_horiz,
  };
}

Color _red(BuildContext context) =>
    context.isPremiumDark ? const Color(0xFFFF6B6B) : const Color(0xFFDC2626);

Color _green(BuildContext context) =>
    context.isPremiumDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
