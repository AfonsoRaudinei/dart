import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:soloforte_app/core/contracts/i_marketing_case_reports_lookup.dart';
import 'package:soloforte_app/core/contracts/i_marketing_case_reports_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_occurrence_access_reader_provider.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/i_marketing_case_repository.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/marketing_case_views_repository.dart';
import 'package:soloforte_app/modules/marketing/data/services/marketing_sync_service.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/marketing_case_status.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/domain/marketing_case_audience.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_case_views_providers.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_case_audience_section.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_case_sheet.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/marketing_case_tier_sheet_border.dart';
import 'package:soloforte_app/modules/settings/presentation/providers/user_profile_provider.dart';

const _author = 'author-1';
const _register = 'register_marketing_case_view';
const _audience = 'get_marketing_case_audience';

void main() {
  setUpAll(() {
    MarketingCaseTierSheetBorder.debugFreezeBorderAnimation = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LocalSessionIdentity.resetForTesting();
  });

  tearDown(LocalSessionIdentity.resetForTesting);

  group('MarketingCaseAudience.fromJson', () {
    test('lê total, não identificados e nomes', () {
      final audience = MarketingCaseAudience.fromJson(
        _response(anonymous: 2, names: ['Ana', 'Bruno']),
      )!;

      expect(audience.total, 4);
      expect(audience.anonymous, 2);
      expect(audience.viewers.map((v) => v.name), ['Ana', 'Bruno']);
    });

    test('nome vazio ou com e-mail vira "Usuário sem nome"', () {
      final audience = MarketingCaseAudience.fromJson(
        _response(names: ['ana@fazenda.com', '  ']),
      )!;

      expect(audience.viewers.map((v) => v.name), [
        'Usuário sem nome',
        'Usuário sem nome',
      ]);
    });

    test('resposta nula (não é o autor) ou fora do formato', () {
      expect(MarketingCaseAudience.fromJson(null), isNull);
      expect(MarketingCaseAudience.fromJson('erro'), isNull);
      expect(MarketingCaseAudience.fromJson({'total': 1}), isNull);
    });
  });

  group('MarketingCaseViewsRepository', () {
    test('usa o mesmo id de aparelho entre instâncias', () async {
      final rpc = _FakeRpc();

      await MarketingCaseViewsRepository(rpc: rpc.call).register('case-1');
      await MarketingCaseViewsRepository(rpc: rpc.call).register('case-2');

      final devices = rpc.calls.map((c) => c.params['p_device_id']).toSet();
      expect(devices, hasLength(1));
      expect(
        devices.single,
        matches(RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')),
      );
      expect(rpc.calls.first.params['p_case_id'], 'case-1');
    });

    test('troca um id guardado que não é UUID', () async {
      SharedPreferences.setMockInitialValues({
        MarketingCaseViewsRepository.deviceIdKey: 'x',
      });

      final id = await MarketingCaseViewsRepository(
        rpc: _FakeRpc().call,
      ).deviceId();

      expect(id, hasLength(36));
    });
  });

  group('MarketingCaseAudienceSection', () {
    testWidgets('autor: registra, depois busca e mostra nomes e datas', (
      tester,
    ) async {
      LocalSessionIdentity.remember(_author);
      final rpc = _FakeRpc(
        response: _response(anonymous: 3, names: ['Ana Souza']),
      );

      await tester.pumpWidget(_section(rpc, _case()));
      await tester.pumpAndSettle();

      expect(rpc.calls.map((c) => c.function), [_register, _audience]);
      expect(find.text('4 pessoas viram'), findsOneWidget);
      expect(find.text('Ana Souza'), findsOneWidget);
      final local = DateTime.utc(2026, 12, 20, 15).toLocal();
      expect(find.text('${local.day}/${local.month}'), findsOneWidget);
      expect(find.text('Não identificados: 3'), findsOneWidget);
    });

    testWidgets('textos para uma pessoa e para ninguém', (tester) async {
      LocalSessionIdentity.remember(_author);

      await tester.pumpWidget(
        _section(_FakeRpc(response: _response(names: ['Ana'])), _case()),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 pessoa viu'), findsOneWidget);
      expect(find.textContaining('Não identificados'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        _section(_FakeRpc(response: _response()), _case()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ninguém viu ainda'), findsOneWidget);
    });

    testWidgets('lista longa começa limitada e abre com "Ver todos"', (
      tester,
    ) async {
      LocalSessionIdentity.remember(_author);
      final names = [for (var i = 1; i <= 8; i++) 'Pessoa $i'];

      await tester.pumpWidget(
        _section(_FakeRpc(response: _response(names: names)), _case()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pessoa 5'), findsOneWidget);
      expect(find.text('Pessoa 6'), findsNothing);

      await tester.tap(find.text('Ver todos (8)'));
      await tester.pumpAndSettle();
      expect(find.text('Pessoa 8'), findsOneWidget);
      expect(find.textContaining('Ver todos'), findsNothing);
    });

    testWidgets('quem não é autor só registra, inclusive sem login', (
      tester,
    ) async {
      final rpc = _FakeRpc(response: _response(names: ['Ana']));

      await tester.pumpWidget(_section(rpc, _case()));
      await tester.pumpAndSettle();

      expect(rpc.calls.map((c) => c.function), [_register]);
      expect(find.text('1 pessoa viu'), findsNothing);
    });

    testWidgets('rascunho, inativo e apagado não registram nem mostram', (
      tester,
    ) async {
      LocalSessionIdentity.remember(_author);
      final rpc = _FakeRpc(response: _response());

      for (final marketingCase in [
        _case(status: MarketingCaseStatus.draft),
        _case(ativo: false),
        _case(deletadoEm: DateTime.utc(2026, 12, 1)),
      ]) {
        await tester.pumpWidget(_section(rpc, marketingCase));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      }

      expect(rpc.calls, isEmpty);
    });

    testWidgets('falha na chamada esconde a seção sem quebrar', (tester) async {
      LocalSessionIdentity.remember(_author);
      final rpc = _FakeRpc(error: Exception('function does not exist'));

      await tester.pumpWidget(_section(rpc, _case()));
      await tester.pumpAndSettle();

      expect(rpc.calls.map((c) => c.function), [_register, _audience]);
      expect(find.textContaining('viu'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sem Supabase inicializado, a seção fica escondida', (
      tester,
    ) async {
      LocalSessionIdentity.remember(_author);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: MarketingCaseAudienceSection(marketingCase: _case()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Text), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('ficha: uma contagem por abertura, mesmo rolando a lista', (
    tester,
  ) async {
    LocalSessionIdentity.remember(_author);
    final rpc = _FakeRpc(response: _response(names: ['Ana']));

    await tester.pumpWidget(_sheet(rpc, open: true));
    await tester.pumpAndSettle();
    expect(find.text('1 pessoa viu'), findsOneWidget);

    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(2000));
    expect(find.text('1 pessoa viu'), findsNothing);
    position.jumpTo(0);
    await tester.pumpAndSettle();

    expect(find.text('1 pessoa viu'), findsOneWidget);
    expect(rpc.calls.where((c) => c.function == _register), hasLength(1));

    await tester.pumpWidget(_sheet(rpc, open: false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_sheet(rpc, open: true));
    await tester.pumpAndSettle();

    expect(rpc.calls.where((c) => c.function == _register), hasLength(2));
  });
}

Map<String, dynamic> _response({
  int anonymous = 0,
  List<String> names = const [],
}) => {
  'total': names.length + anonymous,
  'anonymous': anonymous,
  'viewers': [
    for (final name in names)
      {'name': name, 'last_viewed_at': '2026-12-20T15:00:00+00:00'},
  ],
};

class _FakeRpc {
  _FakeRpc({this.response, this.error});

  final Object? response;
  final Object? error;
  final calls = <({String function, Map<String, dynamic> params})>[];

  Future<Object?> call(String function, Map<String, dynamic> params) async {
    calls.add((function: function, params: params));
    final failure = error;
    if (failure != null) throw failure;
    return function == _audience ? response : null;
  }
}

Override _viewsOverride(_FakeRpc rpc) => marketingCaseViewsRepositoryProvider
    .overrideWithValue(MarketingCaseViewsRepository(rpc: rpc.call));

Widget _section(_FakeRpc rpc, MarketingCase marketingCase) {
  return ProviderScope(
    overrides: [_viewsOverride(rpc)],
    child: MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MarketingCaseAudienceSection(marketingCase: marketingCase),
        ),
      ),
    ),
  );
}

Widget _sheet(_FakeRpc rpc, {required bool open}) {
  return ProviderScope(
    overrides: [
      _viewsOverride(rpc),
      marketingCaseReportsLookupProvider.overrideWithValue(_FakeLookup()),
      marketingCaseRepositoryProvider.overrideWithValue(_FakeCaseRepository()),
      marketingCasesProvider.overrideWith(
        (ref) => _EmptyCasesNotifier(
          ref.watch(marketingCaseRepositoryProvider),
          ref.watch(marketingSyncServiceProvider),
        ),
      ),
      authorizedClientIdsProvider.overrideWith((ref) async => const <String>{}),
      currentUserRoleProvider.overrideWith((ref) => UserRole.consultor),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: open
            ? MarketingCaseSheet(
                marketingCase: _case(descricao: 'Linha de teste\n' * 200),
              )
            : const SizedBox.shrink(),
      ),
    ),
  );
}

MarketingCase _case({
  MarketingCaseStatus status = MarketingCaseStatus.published,
  bool ativo = true,
  DateTime? deletadoEm,
  String? descricao,
}) {
  final now = DateTime.utc(2026, 12, 1);
  return MarketingCase(
    id: 'case-views-1',
    tipo: CaseTipo.resultado,
    visibilidade: PlanoMarketing.ouro,
    lat: -10,
    lng: -48,
    localizacaoTexto: 'Palmas Tocantins',
    produtorFazenda: 'Miguel',
    produtoUtilizado: 'coach',
    dataCase: now,
    descricao: descricao,
    ownerUserId: _author,
    status: status,
    ativo: ativo,
    deletadoEm: deletadoEm,
    criadoEm: now,
    atualizadoEm: now,
  );
}

class _FakeLookup extends Fake implements IMarketingCaseReportsLookup {}

class _FakeCaseRepository extends Fake implements IMarketingCaseRepository {}

class _EmptyCasesNotifier extends MarketingCasesNotifier {
  _EmptyCasesNotifier(
    IMarketingCaseRepository repository,
    MarketingSyncService syncService,
  ) : super(repository, syncService, null) {
    state = const AsyncData([]);
  }

  @override
  Future<void> load({bool forceSync = false}) async {}
}
