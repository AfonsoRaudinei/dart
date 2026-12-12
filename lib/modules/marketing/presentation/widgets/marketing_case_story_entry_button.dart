import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/state/story_chrome_state.dart';
import '../../domain/entities/marketing_case.dart';

/// CTA do sheet de detalhe → abre `/marketing/story`.
class MarketingCaseStoryEntryButton extends StatelessWidget {
  final MarketingCase marketingCase;

  const MarketingCaseStoryEntryButton({required this.marketingCase, super.key});

  @override
  Widget build(BuildContext context) {
    return SheetActionButton(
      icon: Icons.auto_awesome_mosaic_rounded,
      label: 'Ver Story',
      onPressed: () {
        HapticFeedback.lightImpact();
        final caseData = marketingCase;
        final router = GoRouter.of(context);
        final container = ProviderScope.containerOf(context, listen: false);
        container.read(storyReturnCaseIdProvider.notifier).state = caseData.id;
        if (caseData.lat != 0 || caseData.lng != 0) {
          container.read(storyReturnPointProvider.notifier).state = LatLng(
            caseData.lat,
            caseData.lng,
          );
        }
        Navigator.of(context).pop(); // fecha sheet (modal — permitido)
        router.go(AppRoutes.marketingStory, extra: caseData);
      },
    );
  }
}
