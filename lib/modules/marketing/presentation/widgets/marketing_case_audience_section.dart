import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/session/local_session_identity.dart';
import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/marketing_case_status.dart';
import '../../domain/marketing_case_audience.dart';
import '../providers/marketing_case_views_providers.dart';

/// Conta a abertura da ficha e mostra ao autor quem viu o case (ADR-086).
class MarketingCaseAudienceSection extends ConsumerStatefulWidget {
  const MarketingCaseAudienceSection({super.key, required this.marketingCase});

  static const collapsedViewers = 5;

  final MarketingCase marketingCase;

  @override
  ConsumerState<MarketingCaseAudienceSection> createState() =>
      _MarketingCaseAudienceSectionState();
}

class _MarketingCaseAudienceSectionState
    extends ConsumerState<MarketingCaseAudienceSection>
    with AutomaticKeepAliveClientMixin {
  bool _showAll = false;

  // A ListView da ficha é lazy: sem isto, rolar até o fim e voltar contaria
  // uma abertura nova.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final marketingCase = widget.marketingCase;
    if (marketingCase.status != MarketingCaseStatus.published ||
        !marketingCase.ativo ||
        marketingCase.deletadoEm != null) {
      return const SizedBox.shrink();
    }

    final owner = marketingCase.ownerUserId;
    final audience = ref
        .watch(
          marketingCaseViewProvider(
            caseId: marketingCase.id,
            isAuthor:
                owner != null &&
                owner.isNotEmpty &&
                owner == LocalSessionIdentity.resolveUserId(),
          ),
        )
        .valueOrNull;
    if (audience == null) return const SizedBox.shrink();
    return _buildAudience(context, audience);
  }

  Widget _buildAudience(BuildContext context, MarketingCaseAudience audience) {
    final v = SoloForteSheetVisuals.of(context);
    final textTheme = Theme.of(context).textTheme;
    final nameStyle = textTheme.bodyMedium?.copyWith(color: v.titleColor);
    final hintStyle = textTheme.bodySmall?.copyWith(color: v.subtitleColor);
    final viewers = _showAll
        ? audience.viewers
        : audience.viewers.take(MarketingCaseAudienceSection.collapsedViewers);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: v.cardBackground,
          borderRadius: BorderRadius.circular(v.cardRadius),
          border: Border.all(color: v.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _headline(audience.total),
              style: textTheme.titleSmall?.copyWith(
                color: v.titleColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final viewer in viewers)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        viewer.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: nameStyle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(_formatDay(viewer.lastViewedAt), style: hintStyle),
                  ],
                ),
              ),
            if (!_showAll &&
                audience.viewers.length >
                    MarketingCaseAudienceSection.collapsedViewers)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _showAll = true),
                  style: TextButton.styleFrom(
                    foregroundColor: v.iconStroke,
                    padding: EdgeInsets.zero,
                  ),
                  child: Text('Ver todos (${audience.viewers.length})'),
                ),
              ),
            if (audience.anonymous > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Não identificados: ${audience.anonymous}',
                  style: hintStyle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _headline(int total) {
    if (total <= 0) return 'Ninguém viu ainda';
    if (total == 1) return '1 pessoa viu';
    return '$total pessoas viram';
  }

  static String _formatDay(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month';
  }
}
