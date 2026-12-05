import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../../core/contracts/i_producer_crop_calendar_provider.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../data/farm_soy_manejo_params_store.dart';
import '../../data/producer_link_repository.dart';

final producerCropPlantingsProvider =
    FutureProvider.autoDispose<List<ProducerCropPlanting>>((ref) {
      return ref.read(producerCropCalendarProvider).listForProducer();
    });

final farmSoyManejoParamsStoreProvider = Provider<FarmSoyManejoParamsStore>(
  (ref) => FarmSoyManejoParamsStore(),
);

final farmSoyManejoParamsProvider = FutureProvider.autoDispose
    .family<SoyManejoParams, String>((ref, farmId) async {
      final userId = LocalSessionIdentity.resolveUserId();
      if (userId.isEmpty || farmId.isEmpty) return SoyManejoParams.defaults;
      final store = ref.watch(farmSoyManejoParamsStoreProvider);
      return store.paramsForFarm(userId: userId, farmId: farmId);
    });

/// Nome das fazendas liberadas pelo consultor, por id. Sem vínculo ou sem
/// resposta, o calendário segue sem o nome.
final plantiosLinkedFarmNamesProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) async {
      try {
        final clients = await ref
            .read(producerLinkRepositoryProvider)
            .loadLinkedConsultantData();
        return {
          for (final client in clients)
            for (final farm in client.farms)
              if (farm.name.trim().isNotEmpty) farm.id: farm.name.trim(),
        };
      } catch (_) {
        return const {};
      }
    });

final plantiosFarmFilterProvider = StateProvider<String?>((ref) => null);

final plantiosCultivarFilterProvider = StateProvider<String?>((ref) => null);

enum PlantiosViewMode { lista, calendario }

final plantiosViewModeProvider = StateProvider<PlantiosViewMode>(
  (ref) => PlantiosViewMode.lista,
);

enum PlantiosSection { aguardando, proximas, legenda }

/// Seções abertas. O que pede resposta começa aberto; o resto, fechado.
final plantiosExpandedSectionsProvider = StateProvider<Set<PlantiosSection>>(
  (ref) => const {PlantiosSection.aguardando},
);
