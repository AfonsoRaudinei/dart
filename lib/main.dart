import 'dart:async';
import 'package:device_preview/device_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/design/map_pin_appearance.dart';
import 'core/state/map_pin_icon_style.dart';
import 'core/config/app_config.dart';
import 'core/contracts/calendar_marks.dart';
import 'core/contracts/i_client_lookup_provider.dart';
import 'core/contracts/i_agenda_ai_launcher_provider.dart';
import 'core/contracts/i_farm_lookup_provider.dart';
import 'core/contracts/i_visit_client_lookup_provider.dart';
import 'core/contracts/i_visit_session_lookup_provider.dart';
import 'core/contracts/i_visit_session_writer_provider.dart';
import 'core/contracts/i_active_visit_context_lookup_provider.dart';
import 'core/contracts/i_occurrence_read_provider.dart';
import 'core/contracts/i_occurrence_access_reader_provider.dart';
import 'core/contracts/i_producer_visit_calendar_provider.dart';
import 'core/contracts/i_producer_crop_calendar_provider.dart';
import 'core/contracts/i_visit_photo_read_provider.dart';
import 'core/contracts/i_agenda_session_bridge_provider.dart';
import 'core/contracts/i_drawing_field_writer_provider.dart';
import 'core/contracts/i_drawing_owned_copy_writer_provider.dart';
import 'core/contracts/i_producer_invite_writer_provider.dart';
import 'core/contracts/i_shared_consultant_cadastro_writer_provider.dart';
import 'core/contracts/i_producer_property_gateway_provider.dart';
import 'core/contracts/i_field_lookup_provider.dart';
import 'core/contracts/i_teste_execucao_lookup_provider.dart';
import 'core/contracts/i_field_lookup_geofence_provider.dart';
import 'core/contracts/i_opportunity_lookup_provider.dart';
import 'core/contracts/i_agenda_observable.dart';
import 'core/contracts/i_agenda_observable_provider.dart';
import 'core/contracts/i_report_writer_provider.dart';
import 'core/contracts/i_report_share_link_publisher_provider.dart';
import 'core/contracts/i_marketing_case_reports_lookup_provider.dart';
import 'core/contracts/marketing_case_reports_list_provider.dart';
import 'core/database/database_helper.dart';
import 'core/database/database_schema_downgrade_exception.dart';
import 'core/database/database_schema_downgrade_screen.dart';
import 'core/infra/preferences_service.dart';
import 'core/release/app_release_gate.dart';
import 'core/router/app_router.dart';
import 'core/services/notification_service.dart';
import 'core/services/sync_orchestrator.dart';
import 'modules/visitas/domain/visit_route_notification.dart';
import 'core/utils/app_logger.dart';
import 'core/contracts/i_agenda_ai_recommendation_context_lookup_provider.dart';
import 'core/contracts/i_agenda_ai_visit_writer_provider.dart';
import 'core/contracts/i_ndvi_field_presenter_provider.dart';
import 'core/contracts/i_drawing_visible_field_resolver_provider.dart';
import 'core/contracts/i_ndvi_field_cache_retarget_provider.dart';
import 'core/contracts/i_ndvi_field_refresh_provider.dart';
import 'core/contracts/i_ndvi_latest_lookup_provider.dart';
import 'core/contracts/i_ndvi_series_lookup_provider.dart';
import 'core/contracts/i_ndvi_refined_entitlement_provider.dart';
import 'core/contracts/i_report_branding_entitlement_provider.dart';
import 'core/html_templates/report_branding_access.dart';
import 'core/contracts/i_drawing_sync_quota_provider.dart';
import 'core/contracts/i_user_location_lookup_provider.dart';
import 'modules/drawing/presentation/providers/drawing_sync_quota_feedback_provider.dart';
import 'app/adapters/agenda_ai_recommendation_context_adapter.dart';
import 'modules/consultoria/clients/data/clients_repository.dart';
import 'modules/consultoria/clients/infra/client_lookup_adapter.dart';
import 'modules/consultoria/clients/infra/farm_lookup_adapter.dart';
import 'modules/consultoria/clients/infra/producer_property_gateway_adapter.dart';
import 'modules/consultoria/clients/infra/shared_consultant_cadastro_writer_adapter.dart';
import 'modules/consultoria/clients/infra/visit_client_lookup_adapter.dart';
import 'modules/consultoria/farms/data/repositories/farm_repository.dart';
import 'modules/consultoria/clients/infra/active_visit_context_lookup_adapter.dart';
import 'modules/consultoria/fields/data/repositories/field_repository.dart';
import 'modules/consultoria/fields/infra/field_lookup_geofence_adapter.dart';
import 'modules/consultoria/occurrences/infra/occurrence_calendar_marks.dart';
import 'modules/consultoria/occurrences/data/occurrence_repository.dart';
import 'modules/consultoria/occurrences/infra/occurrence_read_adapter.dart';
import 'modules/consultoria/quick_photo/data/quick_photo_repository.dart';
import 'modules/consultoria/quick_photo/infra/quick_photo_read_adapter.dart';
import 'modules/agenda/data/producer_visit_confirmation_store.dart';
import 'modules/agenda/data/repositories/agenda_repository.dart';
import 'modules/agenda/data/services/producer_visit_confirmation_sync.dart';
import 'modules/agenda/domain/use_cases/cancel_event_use_case.dart';
import 'modules/agenda/infra/producer_visit_calendar_adapter.dart';
import 'modules/produtor/infra/producer_crop_calendar_adapter.dart';
import 'modules/produtor/data/soy_manejo_confirmation_store.dart';
import 'modules/produtor/data/soy_manejo_confirmation_sync.dart';
import 'modules/produtor/infra/soy_manejo_confirmations_adapter.dart';
import 'core/contracts/i_soy_manejo_confirmations_provider.dart';
import 'modules/agenda/infra/agenda_session_bridge_adapter.dart';
import 'modules/agenda/infra/agenda_domain_adapters.dart';
import 'modules/agenda/infra/agenda_ai_visit_writer_adapter.dart';
import 'modules/ndvi/infra/ndvi_field_presenter_adapter.dart';
import 'modules/drawing/infra/drawing_visible_field_resolver_adapter.dart';
import 'modules/dashboard/infra/location_lookup_adapter.dart';
import 'modules/ndvi/infra/ndvi_field_cache_retarget_adapter.dart';
import 'modules/ndvi/infra/ndvi_field_refresh_adapter.dart';
import 'modules/ndvi/infra/ndvi_latest_lookup_adapter.dart';
import 'modules/ndvi/infra/ndvi_series_lookup_adapter.dart';
import 'modules/ndvi/presentation/providers/ndvi_providers.dart';
import 'app/shared_visit_client_lookup.dart';
import 'app/sync_registration.dart';
import 'ui/screens/map/layers/linked_consultant_field_layer.dart';
import 'modules/agenda/presentation/providers/agenda_provider.dart';
import 'modules/agenda_ai/infra/agenda_ai_launcher_adapter.dart';
import 'modules/consultoria/relatorios/infra/report_writer_adapter.dart';
import 'modules/consultoria/relatorios/data/report_share_link_service.dart';
import 'modules/carteira/data/opportunity_lookup_impl.dart';
import 'modules/carteira/data/repositories/carteira_repository_impl.dart';
import 'modules/visitas/data/repositories/visit_repository.dart';
import 'modules/visitas/infra/visit_session_lookup_adapter.dart';
import 'modules/visitas/infra/visit_session_writer_adapter.dart';
import 'modules/drawing/infra/drawing_field_writer_adapter.dart';
import 'modules/drawing/infra/drawing_owned_copy_writer_adapter.dart';
import 'modules/drawing/infra/field_lookup_adapter.dart';
import 'modules/drawing/data/data_sources/drawing_local_store.dart';
import 'modules/drawing/infra/teste_execucao_lookup_adapter.dart';
import 'modules/drawing/presentation/providers/drawing_provider.dart';
import 'modules/ndvi/infra/chained_field_lookup.dart';
import 'modules/planos/infra/ndvi_refined_entitlement_adapter.dart';
import 'modules/planos/infra/report_branding_entitlement_adapter.dart';
import 'modules/planos/infra/drawing_sync_quota_adapter.dart';
import 'modules/planos/presentation/providers/plano_providers.dart';
import 'modules/produtor/data/producer_link_repository.dart';
import 'modules/produtor/infra/producer_invite_writer_adapter.dart';
import 'modules/produtor/infra/occurrence_access_reader_adapter.dart';
import 'modules/marketing/infra/marketing_case_reports_lookup_adapter.dart';
import 'modules/map/presentation/providers/visit_completion_observer.dart';
import 'modules/settings/data/settings_repository.dart';
import 'modules/settings/presentation/providers/settings_providers.dart';
import 'ui/theme/premium/premium_app_theme.dart';

const bool _kEnableDevicePreview = bool.fromEnvironment(
  'ENABLE_DEVICE_PREVIEW',
  defaultValue: false,
);

Future<void> main() async {
  // ✅ ensureInitialized() dentro do runZonedGuarded resolve zone mismatch.
  // runZonedGuarded é iniciado ANTES do ensureInitialized para que
  // ambos estejam na mesma zona.
  await runZonedGuarded(
    () async {
      // 🔒 Binding inicializado dentro da zona — resolve zone mismatch
      WidgetsFlutterBinding.ensureInitialized();

      // 🛡 IPA-124: desabilitar download HTTP de fontes GoogleFonts.
      // Sem isso, o app tentava baixar a fonte Inter da internet no primeiro
      // frame — em rede lenta ou offline causava freeze de UI.
      // As fontes do sistema (San Francisco no iOS) são usadas como fallback.
      GoogleFonts.config.allowRuntimeFetching = false;

      // 🛡 Erros do framework Flutter exibidos em vez de tela preta
      FlutterError.onError = FlutterError.presentError;
      ErrorWidget.builder = (details) {
        final message = details.exceptionAsString();
        return _BootErrorApp(error: message);
      };

      // 🛡 IPA-109: mostra splash nativo imediatamente enquanto o boot
      // assíncrono acontece. Elimina o frame preto entre o LaunchScreen
      // nativo do iOS e o primeiro frame do Flutter.
      runApp(const _BootSplashApp());

      try {
        // 1. Validação fail-fast de variáveis de ambiente
        AppConfig.validate();

        // 2. Locale pt_BR para DateFormat
        await initializeDateFormatting('pt_BR', null);

        // 3. Supabase com timeout explícito
        // 🛡 IPA-109: timeout aumentado de 15s → 30s.
        // Em redes 4G/3G lentas 15s era insuficiente, causando queda
        // prematura no _BootErrorApp com tela de erro desnecessária.
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          anonKey: AppConfig.supabaseAnonKey,
        ).timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw TimeoutException(
            'Supabase demorou mais de 30s para inicializar. '
            'Verifique sua conexão.',
          ),
        );

        // 4. SharedPreferences
        final prefs = await SharedPreferences.getInstance();

        // Abrir o banco no boot: SessionController engole falha de
        // repairOrphanUserIds, então o downgrade precisa bloquear aqui.
        try {
          await DatabaseHelper.instance.database;
        } on DatabaseSchemaDowngradeException {
          runApp(const DatabaseSchemaDowngradeScreen());
          return;
        }

        final preferencesService = PreferencesService(prefs);
        final clientsRepository = ClientsRepository();
        final fieldRepository = FieldRepository();
        final agendaRepository = AgendaRepository();
        final carteiraRepository = CarteiraRepositoryImpl();
        final visitRepository = VisitRepository();
        final visitSessionLookup = VisitSessionLookupAdapter(visitRepository);
        final visitSessionWriter = VisitSessionWriterAdapter(visitRepository);

        // 5. App principal
        runApp(
          ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(preferencesService),
              settingsRepositoryProvider.overrideWithValue(
                SettingsRepository(prefs),
              ),
              // ADR-015: implementação concreta de IClientLookup
              clientLookupProvider.overrideWithValue(
                ClientLookupAdapter(clientsRepository),
              ),
              userLocationLookupProvider.overrideWith(
                (ref) => LocationLookupAdapter(ref),
              ),
              agendaAiLauncherProvider.overrideWithValue(
                const AgendaAiLauncherAdapter(),
              ),
              agendaAiRecommendationContextLookupProvider.overrideWithValue(
                AgendaAiRecommendationContextAdapter(
                  carteiraRepository: carteiraRepository,
                  agendaRepository: agendaRepository,
                  clientLookup: ClientLookupAdapter(clientsRepository),
                ),
              ),
              agendaAiVisitWriterProvider.overrideWithValue(
                AgendaAiVisitWriterAdapter(agendaRepository),
              ),
              ndviFieldPresenterProvider.overrideWithValue(
                const NdviFieldPresenterAdapter(),
              ),
              ndviFieldRefreshProvider.overrideWith(
                (ref) => NdviFieldRefreshAdapter(ref),
              ),
              ndviFieldCacheRetargetProvider.overrideWith(
                (ref) => NdviFieldCacheRetargetAdapter(ref),
              ),
              drawingVisibleFieldResolverProvider.overrideWith(
                (ref) => DrawingVisibleFieldResolverAdapter(ref),
              ),
              ndviRefinedEntitlementProvider.overrideWith((ref) {
                return NdviRefinedEntitlementAdapter(
                  ndviRefinedEntitlementForPlan(
                    ref.watch(planoAtivoProvider).valueOrNull,
                  ),
                );
              }),
              // ADR-012 Adendo 3: marca própria nos relatórios só no pago.
              reportBrandingEntitlementProvider.overrideWith((ref) {
                return reportBrandingEntitlementForPlan(
                  ref.watch(planoAtivoProvider).valueOrNull,
                );
              }),
              drawingSyncQuotaProvider.overrideWith((ref) {
                return DrawingSyncQuotaAdapter.fromProviders(
                  planWithAdmin: ref
                      .watch(userPlanWithAdminProvider)
                      .valueOrNull,
                  planoAtivo: ref.watch(planoAtivoProvider).valueOrNull,
                  user: Supabase.instance.client.auth.currentUser,
                );
              }),
              ndviLatestLookupProvider.overrideWith((ref) {
                return NdviLatestLookupAdapter(
                  ref.watch(ndviRepositoryProvider),
                );
              }),
              // Série NDVI só do cache local (ADR-084).
              ndviSeriesLookupProvider.overrideWith((ref) {
                return NdviSeriesLookupAdapter(
                  ref.watch(ndviLocalDatasourceProvider),
                );
              }),
              opportunityLookupProvider.overrideWith((ref) {
                return OpportunityLookupImpl(
                  repository: carteiraRepository,
                  db: DatabaseHelper.instance,
                );
              }),
              // Contrato de fazendas para módulos desacoplados (drawing/).
              iFarmLookupProvider.overrideWithValue(
                FarmLookupAdapter(clientsRepository),
              ),
              // ADR-020 + ADR-071: cadastro próprio e cliente compartilhado.
              visitClientLookupProvider.overrideWith((ref) {
                return SharedVisitClientLookup(
                  owned: VisitClientLookupAdapter(
                    clientsRepository,
                    fieldRepository,
                  ),
                  loadShared: () => loadSharedVisitClientsForLookup(
                    cached: ref
                        .read(linkedConsultantMapClientsProvider)
                        .valueOrNull,
                    loadRemote: () => ref
                        .read(producerLinkRepositoryProvider)
                        .loadLinkedConsultantData(),
                  ),
                );
              }),
              // ADR-020: implementação concreta de IVisitSessionLookup
              visitSessionLookupProvider.overrideWithValue(visitSessionLookup),
              visitSessionWriterProvider.overrideWithValue(visitSessionWriter),
              activeVisitContextLookupProvider.overrideWithValue(
                ActiveVisitContextLookupAdapter(
                  visitSessionLookup,
                  clientsRepository,
                  fieldRepository,
                ),
              ),
              // ADR-073: ocorrências no calendário da agenda
              calendarOccurrenceMarksProvider.overrideWith(
                (ref) => loadOccurrenceCalendarMarks(OccurrenceRepository()),
              ),
              // ADR-024: implementação concreta de IOccurrenceRead
              occurrenceReadProvider.overrideWithValue(
                OccurrenceReadAdapter(OccurrenceRepository()),
              ),
              occurrenceAccessReaderProvider.overrideWith((ref) {
                return OccurrenceAccessReaderAdapter(
                  ref.watch(producerLinkRepositoryProvider),
                );
              }),
              producerCropCalendarProvider.overrideWith((ref) {
                return ProducerCropCalendarAdapter(
                  openDatabase: () => DatabaseHelper.instance.database,
                  fieldWriter: ref.watch(iDrawingFieldWriterProvider),
                );
              }),
              soyManejoConfirmationsProvider.overrideWith((ref) {
                final store = SoyManejoConfirmationStore.local();
                return SoyManejoConfirmationsAdapter(
                  store: store,
                  sync: SoyManejoConfirmationSync(
                    Supabase.instance.client,
                    store,
                  ).syncNow,
                );
              }),
              producerVisitCalendarProvider.overrideWith((ref) {
                final access = ref.watch(occurrenceAccessReaderProvider);
                final store = ProducerVisitConfirmationStore();
                return ProducerVisitCalendarAdapter(
                  store: store,
                  occurrences: ref.watch(occurrenceReadProvider),
                  access: access,
                  sync: ProducerVisitConfirmationSync(
                    Supabase.instance.client,
                    store,
                    access,
                  ),
                );
              }),
              visitPhotoReadProvider.overrideWithValue(
                QuickPhotoReadAdapter(QuickPhotoRepository()),
              ),
              // ADR-024 / ADR-060: bridge atualiza o notifier da agenda.
              agendaSessionBridgeProvider.overrideWith((ref) {
                return AgendaSessionBridgeAdapter(
                  AgendaRepositoryAdapter(ref.watch(agendaRepositoryProvider)),
                  visitSessionWriter: ref.watch(visitSessionWriterProvider),
                  sink: AgendaFieldVisitSinkBinding(ref),
                );
              }),
              // ADR-024: IFieldLookup para geofence_controller (consultoria/fields)
              iFieldLookupGeofenceProvider.overrideWithValue(
                FieldLookupGeofenceAdapter(fieldRepository),
              ),
              // ADR-022: NDVI — drawing primeiro, consultoria/fields como fallback.
              iFieldLookupProvider.overrideWith((ref) {
                return ChainedFieldLookup(
                  primary: FieldLookupAdapter(
                    ref.watch(drawingLocalStoreProvider),
                  ),
                  fallback: FieldLookupGeofenceAdapter(fieldRepository),
                );
              }),
              iTesteExecucaoLookupProvider.overrideWith((ref) {
                final store = ref.watch(drawingLocalStoreProvider);
                return TesteExecucaoLookupAdapter(
                  drawingStore: store,
                  execucaoStore: TesteExecucaoLocalStore(),
                );
              }),
              // Contrato neutro para comandos sobre talhoes do mapa.
              iDrawingFieldWriterProvider.overrideWith((ref) {
                return DrawingFieldWriterAdapter(
                  ref.watch(drawingRepositoryProvider),
                );
              }),
              iDrawingOwnedCopyWriterProvider.overrideWith((ref) {
                return DrawingOwnedCopyWriterAdapter(
                  ref.watch(drawingLocalStoreProvider),
                );
              }),
              producerInviteWriterProvider.overrideWith((ref) {
                return ProducerInviteWriterAdapter(
                  ref.watch(producerLinkRepositoryProvider),
                );
              }),
              sharedConsultantCadastroWriterProvider.overrideWith((ref) {
                return SharedConsultantCadastroWriterAdapter(
                  drawingCopyWriter: ref.watch(iDrawingOwnedCopyWriterProvider),
                );
              }),
              producerPropertyGatewayProvider.overrideWith((ref) {
                return ProducerPropertyGatewayAdapter(
                  supabase: Supabase.instance.client,
                  clientsRepository: clientsRepository,
                  farmRepository: FarmRepository(),
                  fieldRepository: fieldRepository,
                );
              }),
              // ADR-025: AgendaObservableState neutro para visit_completion_observer
              agendaObservableProvider.overrideWith((ref) {
                final agendaState = ref.watch(agendaProvider);
                return AgendaObservableState(
                  sessions: agendaState.sessions
                      .map(
                        (s) => AgendaSessionData(
                          id: s.id,
                          startAtReal: s.startAtReal,
                          endAtReal: s.endAtReal,
                          createdBy: s.createdBy,
                          cancelada: s.notasFinais == visitSessionCancelledNote,
                        ),
                      )
                      .toList(),
                  events: agendaState.events
                      .map(
                        (e) => AgendaEventData(
                          id: e.id,
                          clienteId: e.clienteId,
                          visitSessionId: e.visitSessionId,
                          fazendaId: e.fazendaId,
                          talhaoId: e.talhaoId,
                        ),
                      )
                      .toList(),
                  ready: agendaState.hasLoaded,
                );
              }),
              // ADR-025: IReportWriter para visit_completion_observer (DT-025-7)
              reportWriterProvider.overrideWith(
                (ref) => ReportWriterAdapter(ref),
              ),
              reportShareLinkPublisherProvider.overrideWithValue(
                ReportShareLinkService(Supabase.instance.client),
              ),
              // ADR-050: Marketing Cases em Relatórios via contrato neutro
              marketingCaseReportsLookupProvider.overrideWith(
                (ref) => MarketingCaseReportsLookupAdapter(ref),
              ),
              marketingCaseReportsListProvider.overrideWith(
                (ref) => ref.watch(marketingCaseReportsListImplProvider),
              ),
            ],
            child: const SoloForteApp(),
          ),
        );
      } catch (error) {
        // 🛡 Qualquer falha no boot → tela de erro amigável
        // Nunca tela preta, nunca processo silencioso
        runApp(_BootErrorApp(error: error));
      }
    },
    (error, stack) {
      // 🛡 Erros assíncronos não capturados após o boot
      AppLogger.error(
        'Erro assíncrono não capturado após o boot',
        tag: 'Main',
        error: error,
        stackTrace: stack,
      );
      // Não chamar runApp aqui (zona diferente pode disparar "Zone mismatch").
      // O app já está renderizado; apenas registramos o erro global.
    },
  );
}

class SoloForteApp extends ConsumerStatefulWidget {
  const SoloForteApp({super.key});

  @override
  ConsumerState<SoloForteApp> createState() => _SoloForteAppState();
}

class _SoloForteAppState extends ConsumerState<SoloForteApp> {
  bool get _useDevicePreview =>
      !const bool.fromEnvironment('dart.vm.product') && _kEnableDevicePreview;

  @override
  void initState() {
    super.initState();
    // Registrar módulos cedo: SessionController.build() pode pedir hydrate
    // antes do primeiro frame. Sem isto o primeiro triggerSync roda vazio.
    // Sync só após JWT (SessionAuthenticated). Sem triggerSync no first-frame.
    registerSyncModules(
      ref.read(syncOrchestratorProvider),
      preferences: ref.read(preferencesServiceProvider),
      resolveDrawingSyncQuota: () => ref.read(drawingSyncQuotaProvider),
      onDrawingSyncQuotaOmitted: (count) {
        ref.read(drawingSyncQuotaOmittedProvider.notifier).state = count;
      },
    );

    // Renderers de relatório leem o direito à marca própria (ADR-012 Ad. 3).
    // Nulo (plano ainda não lido) mantém o último valor conhecido.
    ref.listenManual<bool?>(reportBrandingEntitlementProvider, (_, allowed) {
      if (allowed != null) ReportBrandingAccess.configure(allowed: allowed);
    }, fireImmediately: true);

    final notifications = NotificationService();
    notifications.onNotificationResponse = (payload) {
      final location = mapFocusLocationFromNotificationPayload(payload);
      if (location == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(routerProvider).go(location);
      });
    };
    unawaited(notifications.init());

    // VisitCompletionObserver (ADR-010): conclusão de visita → RelatorioTecnico.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(visitCompletionObserverProvider);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeProvider);

    return MaterialApp.router(
      title: 'SoloForte',
      theme: PremiumAppTheme.themeFor(themeMode),
      darkTheme: PremiumAppTheme.darkTheme,
      themeMode: PremiumAppTheme.themeModeFor(themeMode),
      routerConfig: router,
      locale: _useDevicePreview
          ? DevicePreview.locale(context)
          : const Locale('pt', 'BR'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('pt', 'BR')],
      debugShowCheckedModeBanner: false,
      // Fallback para erro crítico durante build do router
      builder: (context, child) {
        final appChild =
            child ??
            const Scaffold(
              // 🛡 IPA-123: background branco explícito no fallback do builder
              backgroundColor: Colors.white,
              body: Center(
                child: Text(
                  'Erro ao carregar aplicativo',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            );
        // Aparência dos pinos para todo o app, inclusive sheets e diálogos.
        final gated = Consumer(
          builder: (context, ref, child) => MapPinAppearance(
            style: ref.watch(mapPinIconStylePreferenceProvider),
            animate: true,
            child: child!,
          ),
          child: AppReleaseGate(child: appChild),
        );
        if (_useDevicePreview) {
          return DevicePreview.appBuilder(context, gated);
        }
        return gated;
      },
    );
  }
}

/// Widget de splash exibido imediatamente no início do boot.
/// Elimina o frame preto entre o LaunchScreen nativo do iOS e o primeiro
/// frame do Flutter, enquanto Supabase/SharedPreferences inicializam.
/// Usa apenas recursos nativos (sem fontes/assets externos) para garantir
/// exibição correta em qualquer condição de build.
class _BootSplashApp extends StatelessWidget {
  const _BootSplashApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Color(0xFFFFFFFF),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: Color(0xFF34C759),
                ),
              ),
              SizedBox(height: 24),
              Text(
                'Carregando...',
                style: TextStyle(
                  color: Color(0xFF888888),
                  fontSize: 14,
                  fontFamily:
                      null, // fonte do sistema — sem dependência de assets
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Widget de fallback exibido quando o boot falha.
/// Garante que o usuário veja uma mensagem clara em vez de tela preta.
class _BootErrorApp extends StatelessWidget {
  final Object error;
  const _BootErrorApp({required this.error});

  String get _friendlyMessage {
    final msg = error.toString();
    final lower = msg.toLowerCase();

    if (lower.contains('supabase_url') ||
        lower.contains('supabase_anon_key') ||
        lower.contains('placeholder') ||
        lower.contains('seu-projeto.supabase.co')) {
      return 'Não conseguimos abrir o app agora.\nFale com o suporte: suporte@soloforte.com';
    }
    if (lower.contains('timeout') || lower.contains('15s')) {
      return 'A conexão está lenta.\nConfira sua internet e tente de novo.';
    }
    if (lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('host lookup')) {
      return 'Você está sem internet.\nConfira o Wi-Fi ou os dados móveis.';
    }
    if (lower.contains('certificate') || lower.contains('ssl')) {
      return 'Não deu para abrir uma conexão segura.\nFale com o suporte: suporte@soloforte.com';
    }
    // Produção: mensagem genérica — não expor detalhes técnicos
    const isProduction = bool.fromEnvironment('dart.vm.product');
    if (isProduction) {
      return 'Não conseguimos abrir o app agora.\nFale com o suporte: suporte@soloforte.com';
    }
    // Debug: exibe o erro completo para o desenvolvedor
    return 'Erro de inicialização:\n\n$error';
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        // 🛡 IPA-109: fundo branco garante legibilidade mesmo se fontes
        // customizadas não forem embarcadas corretamente no bundle.
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.cloud_off_outlined,
                    color: Color(0xFF888888),
                    size: 64,
                  ),
                  const SizedBox(height: 24),
                  // 🛡 fontFamily: null → usa fonte do sistema (San Francisco no iOS)
                  // garantindo que o texto seja exibido sem dependências de assets.
                  Text(
                    _friendlyMessage,
                    style: const TextStyle(
                      color: Color(0xFF333333),
                      fontSize: 15,
                      height: 1.6,
                      fontFamily: null,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 40),
                  TextButton(
                    onPressed: () {
                      // Hot restart não funciona em produção — orienta o usuário
                      // a fechar e reabrir o app manualmente
                    },
                    child: const Text(
                      'Feche e reabra o aplicativo',
                      style: TextStyle(
                        color: Color(0xFF34C759),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        fontFamily: null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
