import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_opportunity_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/opportunity_summary.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';
import 'package:soloforte_app/modules/agenda/domain/entities/event.dart';
import 'package:soloforte_app/modules/agenda/domain/services/agenda_html_export_service.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';

final agendaExportProvider = FutureProvider.autoDispose
    .family<String, List<Event>>((ref, events) async {
      final clientLookup = ref.watch(clientLookupProvider);
      final farmLookup = ref.watch(iFarmLookupProvider);
      final opportunityLookup = ref.watch(opportunityLookupProvider);
      final brandingNotifier = ref.watch(reportBrandingProvider.notifier);
      final clientIds = events.map((event) => event.clienteId).toSet();
      final farmIds = events
          .map((event) => event.fazendaId)
          .whereType<String>()
          .toSet();

      final clientEntries = await Future.wait(
        clientIds.map((clientId) async {
          final client = await clientLookup.findById(clientId);
          return MapEntry(clientId, client);
        }),
      );

      final farmEntries = await Future.wait(
        farmIds.map((farmId) async {
          try {
            final farm = await farmLookup.findById(farmId);
            return MapEntry(farmId, farm?.name ?? '—');
          } catch (_) {
            return MapEntry(farmId, '—');
          }
        }),
      );

      final opportunityEntries = await Future.wait(
        clientIds.map((clientId) async {
          final opportunities = await opportunityLookup.getOpenOpportunities(
            clientId,
          );
          return MapEntry(clientId, opportunities);
        }),
      );

      try {
        await brandingNotifier.refreshRemote();
      } catch (e) {
        AppLogger.warning(
          'Export da agenda segue com a marca salva no aparelho.',
          tag: 'Agenda',
          error: e,
        );
      }
      final branding = ref.read(reportBrandingProvider);

      return AgendaHtmlExportService().export(
        events: events,
        reportBrandName: branding.brandName,
        reportLogoPath: branding.logoPath,
        clientes: <String, ClientSummary>{
          for (final entry in clientEntries)
            if (entry.value != null) entry.key: entry.value!,
        },
        fazendas: <String, String>{
          for (final entry in farmEntries) entry.key: entry.value,
        },
        oportunidades: <String, List<OpportunitySummary>>{
          for (final entry in opportunityEntries) entry.key: entry.value,
        },
      );
    });
