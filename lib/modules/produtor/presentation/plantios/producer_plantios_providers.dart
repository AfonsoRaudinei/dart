import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../data/farm_soy_manejo_params_store.dart';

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

final plantiosFarmFilterProvider = StateProvider<String?>((ref) => null);

final plantiosCultivarFilterProvider = StateProvider<String?>((ref) => null);

enum PlantiosViewMode { lista, calendario }

final plantiosViewModeProvider = StateProvider<PlantiosViewMode>(
  (ref) => PlantiosViewMode.lista,
);