import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/session/local_session_identity.dart';
import '../core/contracts/i_drawing_sync_quota.dart';
import '../core/infra/preferences_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/push_device_registrar.dart';
import '../core/services/sync_orchestrator.dart';
import '../core/database/database_helper.dart';
import '../modules/consultoria/services/agronomic_sync_service.dart';
import '../modules/drawing/data/data_sources/drawing_sync_service.dart';
import '../modules/consultoria/occurrences/data/occurrence_photo_upload.dart';
import '../modules/consultoria/occurrences/data/occurrence_repository.dart';
import '../modules/consultoria/occurrences/data/occurrence_sync_service.dart';
import '../modules/consultoria/occurrences/infra/occurrence_read_adapter.dart';
import '../modules/visitas/data/repositories/visit_sync_service.dart';
import '../modules/agenda/data/services/agenda_sync_service.dart';
import '../modules/agenda/data/services/producer_visit_confirmation_sync.dart';
import '../modules/agenda/data/producer_visit_confirmation_store.dart';
import '../modules/agenda/data/repositories/agenda_repository.dart';
import '../modules/produtor/data/farm_soy_manejo_params_store.dart';
import '../modules/produtor/data/producer_field_planting_store.dart';
import '../modules/produtor/data/producer_field_planting_sync.dart';
import '../modules/produtor/data/farm_soy_manejo_params_sync.dart';
import '../modules/produtor/data/producer_link_repository.dart';
import '../modules/produtor/data/soy_manejo_confirmation_store.dart';
import '../modules/produtor/data/soy_manejo_confirmation_sync.dart';
import '../modules/produtor/infra/occurrence_access_reader_adapter.dart';
import '../modules/consultoria/relatorios/data/relatorio_combinado_sync_service.dart';
import '../modules/consultoria/relatorios/data/relatorio_sync_service.dart';
import '../modules/consultoria/relatorios/repositories/relatorio_repository_impl.dart';
import '../modules/marketing/data/repositories/marketing_case_repository_impl.dart';
import '../modules/marketing/data/services/marketing_sync_service.dart';
import '../modules/carteira/data/carteira_sync_service.dart';
import '../modules/estoque/data/estoque_sync_service.dart';
import 'producer_linked_drawing_sync_service.dart';

void registerSyncModules(
  SyncOrchestrator orchestrator, {
  IDrawingSyncQuota Function()? resolveDrawingSyncQuota,
  void Function(int quotaOmitted)? onDrawingSyncQuotaOmitted,
  PreferencesService? preferences,
}) {
  final supabase = Supabase.instance.client;
  orchestrator.registerModule(AgronomicSyncModule(supabase));
  orchestrator.registerModule(CarteiraSyncModule(supabase));
  orchestrator.registerModule(
    DrawingSyncModule(
      resolveDrawingSyncQuota: resolveDrawingSyncQuota,
      onQuotaOmitted: onDrawingSyncQuotaOmitted,
    ),
  );
  orchestrator.registerModule(ProducerLinkedDrawingSyncModule(supabase));
  orchestrator.registerModule(VisitSyncModule(supabase));
  orchestrator.registerModule(
    OccurrenceSyncModule(
      supabase,
      photoUploadLedger: preferences == null
          ? null
          : PreferencesOccurrencePhotoUploadLedger(preferences),
      preferences: preferences,
      sharedPinNotifier: NotificationService(),
      takeRemotePinIds: takeRemoteSharedPinIds,
    ),
  );
  orchestrator.registerModule(AgendaSyncModule(supabase));
  orchestrator.registerModule(ProducerVisitConfirmationSyncModule(supabase));
  orchestrator.registerModule(RelatorioSyncModule(supabase));
  orchestrator.registerModule(RelatorioCombinadoSyncModule(supabase));
  orchestrator.registerModule(MarketingSyncModule(supabase));
  orchestrator.registerModule(FarmSoyManejoParamsSyncModule(supabase));
  orchestrator.registerModule(ProducerFieldPlantingSyncModule(supabase));
  orchestrator.registerModule(EstoqueSyncModule(supabase));
  orchestrator.registerModule(SoyManejoConfirmationSyncModule(supabase));
}

class AgronomicSyncModule implements SyncModule {
  final SupabaseClient supabase;
  AgronomicSyncModule(this.supabase);
  @override
  String get name => 'Dados Agronômicos';
  @override
  int get syncTier => 0;
  @override
  Future<void> sync() => AgronomicSyncService(supabase).syncNow();
}

class CarteiraSyncModule implements SyncModule {
  final SupabaseClient supabase;
  CarteiraSyncModule(this.supabase);
  @override
  String get name => 'Carteira';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() => CarteiraSyncService(supabase: supabase).syncNow();
}

class DrawingSyncModule implements SyncModule {
  DrawingSyncModule({this.resolveDrawingSyncQuota, this.onQuotaOmitted});

  final IDrawingSyncQuota Function()? resolveDrawingSyncQuota;
  final void Function(int quotaOmitted)? onQuotaOmitted;

  @override
  String get name => 'Desenhos e Mapas';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() async {
    final result = await DrawingSyncService(
      resolveDrawingSyncQuota: resolveDrawingSyncQuota,
    ).synchronize();
    final omitted = result.quotaOmitted;
    if (omitted > 0) {
      onQuotaOmitted?.call(omitted);
    }
  }
}

class ProducerLinkedDrawingSyncModule implements SyncModule {
  ProducerLinkedDrawingSyncModule(this.supabase);

  final SupabaseClient supabase;

  @override
  String get name => 'Desenhos vinculados (produtor)';

  @override
  int get syncTier => 1;

  @override
  Future<void> sync() => ProducerLinkedDrawingSyncService(
    supabase: supabase,
    linkRepository: ProducerLinkRepository(supabase),
  ).pullLinkedDrawings();
}

class OccurrenceSyncModule implements SyncModule {
  OccurrenceSyncModule(
    this.supabase, {
    this.photoUploadLedger,
    this.preferences,
    this.sharedPinNotifier,
    this.takeRemotePinIds,
  });

  final SupabaseClient supabase;
  final OccurrencePhotoUploadLedger? photoUploadLedger;
  final PreferencesService? preferences;
  final NotificationService? sharedPinNotifier;
  final Future<List<String>> Function()? takeRemotePinIds;

  @override
  String get name => 'Ocorrências';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() => OccurrenceSyncService(
    supabase,
    OccurrenceAccessReaderAdapter(ProducerLinkRepository(supabase)),
    photoUploadLedger: photoUploadLedger,
    preferences: preferences,
    sharedPinNotifier: sharedPinNotifier,
    takeRemotePinIds: takeRemotePinIds,
  ).syncOccurrences();
}

class ProducerVisitConfirmationSyncModule implements SyncModule {
  ProducerVisitConfirmationSyncModule(this.supabase);

  final SupabaseClient supabase;

  @override
  String get name => 'Confirmação de visita';

  @override
  int get syncTier => 1;

  @override
  Future<void> sync() {
    final access = OccurrenceAccessReaderAdapter(
      ProducerLinkRepository(supabase),
    );
    return ProducerVisitConfirmationSync(
      supabase,
      ProducerVisitConfirmationStore(),
      access,
    ).pushPending().then((_) {
      return ProducerVisitConfirmationSync(
        supabase,
        ProducerVisitConfirmationStore(),
        access,
      ).pull();
    });
  }
}

class VisitSyncModule implements SyncModule {
  final SupabaseClient supabase;
  VisitSyncModule(this.supabase);
  @override
  String get name => 'Visitas Técnicas';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() => VisitSyncService(supabase).syncVisits();
}

class AgendaSyncModule implements SyncModule {
  final SupabaseClient supabase;
  AgendaSyncModule(this.supabase);
  @override
  String get name => 'Agenda e Visitas';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() {
    final repository = AgendaRepository();
    return AgendaSyncService(supabase, repository).sync();
  }
}

class RelatorioSyncModule implements SyncModule {
  final SupabaseClient supabase;
  RelatorioSyncModule(this.supabase);
  @override
  String get name => 'Relatórios';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() => RelatorioSyncService(
    repository: RelatorioRepositoryImpl(),
    supabase: supabase,
    occurrencesForClient: (clientId) =>
        OccurrenceReadAdapter(OccurrenceRepository()).getByClientId(clientId),
  ).syncNow();
}

class RelatorioCombinadoSyncModule implements SyncModule {
  final SupabaseClient supabase;
  RelatorioCombinadoSyncModule(this.supabase);
  @override
  String get name => 'Relatórios combinados';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() =>
      RelatorioCombinadoSyncService(supabase: supabase).syncNow();
}

class MarketingSyncModule implements SyncModule {
  final SupabaseClient supabase;
  MarketingSyncModule(this.supabase);
  @override
  String get name => 'Marketing';
  @override
  int get syncTier => 1;
  @override
  Future<void> sync() => MarketingSyncService(
    MarketingCaseRepositoryImpl(supabase),
    currentUserId: () {
      final id = LocalSessionIdentity.resolveUserId();
      return id.isEmpty ? null : id;
    },
  ).syncNow();
}

class FarmSoyManejoParamsSyncModule implements SyncModule {
  FarmSoyManejoParamsSyncModule(this.supabase);

  final SupabaseClient supabase;

  @override
  String get name => 'Manejo soja (fazenda)';

  @override
  int get syncTier => 1;

  @override
  Future<void> sync() =>
      FarmSoyManejoParamsSync(supabase, FarmSoyManejoParamsStore()).syncNow();
}

class ProducerFieldPlantingSyncModule implements SyncModule {
  ProducerFieldPlantingSyncModule(this.supabase);

  final SupabaseClient supabase;

  @override
  String get name => 'Plantio do produtor';

  @override
  int get syncTier => 1;

  @override
  Future<void> sync() => ProducerFieldPlantingSync(
    supabase,
    ProducerFieldPlantingStore(() => DatabaseHelper.instance.database),
  ).syncNow();
}

class EstoqueSyncModule implements SyncModule {
  EstoqueSyncModule(this.supabase);

  final SupabaseClient supabase;

  @override
  String get name => 'Estoque';

  @override
  int get syncTier => 1;

  @override
  Future<void> sync() => EstoqueSyncService(supabase: supabase).syncNow();
}

class SoyManejoConfirmationSyncModule implements SyncModule {
  SoyManejoConfirmationSyncModule(this.supabase);

  final SupabaseClient supabase;

  @override
  String get name => 'Confirmações do manejo';

  @override
  int get syncTier => 1;

  @override
  Future<void> sync() => SoyManejoConfirmationSync(
    supabase,
    SoyManejoConfirmationStore.local(),
  ).syncNow();
}
