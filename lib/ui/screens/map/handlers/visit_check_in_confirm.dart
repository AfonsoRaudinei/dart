import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/modules/dashboard/services/location_service.dart';
import 'package:soloforte_app/modules/visitas/presentation/controllers/visit_controller.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

/// Confirma check-in de visita: GPS + início de sessão + feedback + fechamento do modal.
Future<void> confirmVisitCheckIn({
  required BuildContext context,
  required WidgetRef ref,
  required VoidCallback onCloseModal,
  required String clientId,
  String? farmId,
  String? areaId,
  String? activityType,
}) async {
  final locationService = LocationService();
  final isAvailable = await locationService.checkAvailability();

  if (!context.mounted) return;

  if (!isAvailable) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Não achamos sua posição. Confira se o GPS está ligado.'),
        backgroundColor: PremiumTokens.alertError,
      ),
    );
    return;
  }

  final fix = await locationService.getCurrentPositionForCheckIn();

  if (!context.mounted) return;

  if (fix == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Não achamos sua posição. Confira se o GPS está ligado.'),
        backgroundColor: PremiumTokens.alertError,
      ),
    );
    return;
  }

  await ref
      .read(visitControllerProvider.notifier)
      .startSession(
        clientId,
        areaId,
        activityType,
        fix.position.latitude,
        fix.position.longitude,
        farmId: farmId,
      );

  if (!context.mounted) return;

  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Visita iniciada. Bom trabalho!'),
      backgroundColor: PremiumTokens.brandGreenDark,
    ),
  );
  onCloseModal();
}
