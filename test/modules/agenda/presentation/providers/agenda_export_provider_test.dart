import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_opportunity_lookup.dart';
import 'package:soloforte_app/core/contracts/i_opportunity_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/opportunity_summary.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/agenda/domain/entities/event.dart';
import 'package:soloforte_app/modules/agenda/domain/enums/event_status.dart';
import 'package:soloforte_app/modules/agenda/domain/enums/event_type.dart';
import 'package:soloforte_app/modules/agenda/presentation/providers/agenda_export_provider.dart';
import 'package:soloforte_app/modules/settings/data/settings_repository.dart';
import 'package:soloforte_app/modules/settings/domain/settings_models.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/settings_providers.dart';

class _ClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FarmLookup implements IFarmLookup {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _OpportunityLookup implements IOpportunityLookup {
  @override
  Future<List<OpportunitySummary>> getOpenOpportunities(
    String clientId,
  ) async => const [];
}

class _SignedOutRemote extends ReportBrandingRemote {
  const _SignedOutRemote();

  @override
  String? get userId => null;
}

class _DocumentsAt extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _DocumentsAt(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

class _Repository extends SettingsRepository {
  _Repository(super.prefs) : super(remote: const _SignedOutRemote());

  bool failRefresh = false;
  String? nameFromRefresh;
  Duration refreshDelay = const Duration(milliseconds: 20);

  @override
  Future<ReportBrandingState> restoreLocalLogoIfNeeded() async {
    await Future<void>.delayed(refreshDelay);
    if (failRefresh) throw StateError('sem rede');
    final local = loadReportBranding();
    return local.copyWith(brandName: nameFromRefresh ?? local.brandName);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Repository repository;
  late ProviderContainer container;
  late Directory dir;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('agenda_export_provider_');
    final logo = File('${dir.path}/logo.png')..writeAsBytesSync([1, 2, 3]);
    PathProviderPlatform.instance = _DocumentsAt(dir.path);
    SharedPreferences.setMockInitialValues({
      'report_brand_name': 'Nome no aparelho',
      'report_logo_path': logo.path,
      'report_logo_user_id': 'user-a',
    });
    LocalSessionIdentity.remember('user-a');
    repository = _Repository(await SharedPreferences.getInstance());
    container = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(repository),
        clientLookupProvider.overrideWithValue(_ClientLookup()),
        iFarmLookupProvider.overrideWithValue(_FarmLookup()),
        opportunityLookupProvider.overrideWithValue(_OpportunityLookup()),
      ],
    );
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    container.dispose();
    LocalSessionIdentity.resetForTesting();
    dir.deleteSync(recursive: true);
  });

  List<Event> dayEvents() => [
    Event(
      id: 'e1',
      tipo: EventType.visitaTecnica,
      clienteId: 'c1',
      titulo: 'Visita tecnica',
      dataInicioPlanejada: DateTime(2026, 7, 7, 8),
      dataFimPlanejada: DateTime(2026, 7, 7, 10),
      status: EventStatus.agendado,
      createdAt: DateTime(2026, 7, 1),
      updatedAt: DateTime(2026, 7, 1),
      syncStatus: 'pending',
    ),
  ];

  // Mesma chamada da tela do dia: lê o future sem deixar ouvinte.
  Future<String> export() =>
      container.read(agendaExportProvider(dayEvents()).future);

  test('export leva o logo e a marca lida depois do refresh', () async {
    repository.nameFromRefresh = 'Nome atualizado';

    final html = await export();

    expect(
      html,
      contains('<span class="sf-issuer-name">Nome atualizado</span>'),
    );
    expect(html, contains('src="data:image/png;base64,AQID"'));
  });

  test('export termina mesmo com o provider descartado no refresh', () async {
    repository.nameFromRefresh = 'Nome atualizado';
    repository.refreshDelay = const Duration(milliseconds: 200);
    final provider = agendaExportProvider(dayEvents());

    var finished = false;
    final pending = container.read(provider.future).whenComplete(() {
      finished = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(finished, isFalse);
    expect(container.exists(provider), isFalse);

    expect(
      await pending,
      contains('<span class="sf-issuer-name">Nome atualizado</span>'),
    );
    expect(container.exists(provider), isFalse);
  });

  test('falha no refresh não impede o export', () async {
    repository.failRefresh = true;
    // O notifier já dispara um refresh sozinho ao nascer.
    await runZonedGuarded(() async {
      container.read(reportBrandingProvider);
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }, (_, _) {});

    final html = await export();

    expect(
      html,
      contains('<span class="sf-issuer-name">Nome no aparelho</span>'),
    );
  });
}
