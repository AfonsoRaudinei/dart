import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/i_marketing_case_repository.dart';
import 'package:soloforte_app/modules/marketing/data/services/marketing_sync_service.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/marketing_case_status.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/marketing/domain/marketing_visibility_policy.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/domain/plano_cache_unavailable_exception.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';

void main() {
  group('marketingPublishBlockedByPlan', () {
    test('plano free bloqueia ouro na primeira publicação (cota 0)', () {
      final plano = UserPlan.free(userId: 'u1');
      final cases = <MarketingCase>[];

      expect(
        marketingPublishBlockedByPlan(
          plano: plano,
          cases: cases,
          publishingCaseId: 'new-case',
          visibilidade: PlanoMarketing.ouro,
        ),
        isTrue,
      );
    });

    test('cases privados published não gastam cota do bronze pago', () {
      final plano = _paidBronze('u1');
      final privados = List.generate(
        8,
        (i) => _publishedCase('privado-$i', visibilidade: 'bronze'),
      );

      expect(
        marketingPublishBlockedByPlan(
          plano: plano,
          cases: privados,
          publishingCaseId: 'novo',
          visibilidade: PlanoMarketing.bronze,
        ),
        isFalse,
      );
    });

    test('bronze pago bloqueia na 6ª case bronze', () {
      final plano = _paidBronze('u1');
      final cases = List.generate(
        5,
        (i) => _publishedCase(
          'existing-$i',
          visibilidade: 'bronze',
          liberadoEm: _liberadoEm,
        ),
      );

      expect(
        marketingPublishBlockedByPlan(
          plano: plano,
          cases: cases,
          publishingCaseId: 'new-case',
          visibilidade: PlanoMarketing.bronze,
        ),
        isTrue,
      );
    });
  });

  group('publishCaseDetailed plano fail-open', () {
    test(
      'PlanoCacheUnavailableException não aplica teto local e segue para saveCase',
      () async {
        final repo = _RecordingRepo();
        final container = _container(
          repo: repo,
          planoOverride: (ref) async =>
              throw const PlanoCacheUnavailableException(expired: true),
          seed: const [],
        );
        addTearDown(container.dispose);

        final published = _publishedCase('mkt-new');
        final outcome = await container
            .read(marketingCasesProvider.notifier)
            .publishCaseDetailed(published);

        expect(outcome.isSuccess, isTrue);
        expect(outcome.error, isNull);
        expect(repo.saveCalls, 1);
        expect(
          container.read(marketingCasesProvider).valueOrNull,
          contains(published),
        );
      },
    );

    test(
      'bronze pago bloqueia na 6ª case bronze antes do optimistic',
      () async {
        final repo = _RecordingRepo();
        final atLimit = List.generate(
          5,
          (i) => _publishedCase(
            'on-map-$i',
            visibilidade: 'bronze',
            liberadoEm: _liberadoEm,
          ),
        );
        final container = _container(
          repo: repo,
          planoOverride: (ref) async => _paidBronze('u1'),
          seed: atLimit,
        );
        addTearDown(container.dispose);

        final publishing = _publishedCase('mkt-sixth', visibilidade: 'bronze');
        final outcome = await container
            .read(marketingCasesProvider.notifier)
            .publishCaseDetailed(publishing);

        expect(outcome.isSuccess, isFalse);
        final error = outcome.error;
        expect(error, isA<MarketingPlanLimitException>());
        final limitEx = error! as MarketingPlanLimitException;
        expect(limitEx.metal, 'bronze');
        expect(limitEx.limite, 5);
        expect(repo.saveCalls, 0);
        expect(
          container.read(marketingCasesProvider).valueOrNull,
          isNot(contains(publishing)),
        );
      },
    );

    test('bronze pago grava liberado_em ao publicar com sucesso', () async {
      final repo = _CaptureRepo();
      final container = _container(
        repo: repo,
        planoOverride: (ref) async => _paidBronze('u1'),
        seed: const [],
      );
      addTearDown(container.dispose);

      final publishing = _publishedCase('mkt-liberado', visibilidade: 'bronze');
      final outcome = await container
          .read(marketingCasesProvider.notifier)
          .publishCaseDetailed(publishing);

      expect(outcome.isSuccess, isTrue);
      final saved = repo.lastSaved;
      expect(saved, isNotNull);
      expect(saved!.liberadoEm, isNotNull);
      expect(saved.publicoAte, isNotNull);
      expect(
        saved.publicoAte,
        MarketingVisibilityPolicy.publicoAteParaMetal(
          PlanoMarketing.bronze,
          saved.liberadoEm!,
        ),
      );
    });

    test('plano free grava case published sem liberado_em', () async {
      final repo = _CaptureRepo();
      final container = _container(
        repo: repo,
        planoOverride: (ref) async => UserPlan.free(userId: 'u1'),
        seed: const [],
      );
      addTearDown(container.dispose);

      final publishing = _publishedCase('mkt-free', visibilidade: 'ouro')
          .copyWith(
            liberadoEm: DateTime.utc(2026, 1, 1),
            publicoAte: DateTime.utc(2026, 7, 1),
          );
      final outcome = await container
          .read(marketingCasesProvider.notifier)
          .publishCaseDetailed(publishing);

      expect(outcome.isSuccess, isTrue);
      expect(repo.saveCalls, 1);
      final saved = repo.lastSaved;
      expect(saved, isNotNull);
      expect(saved!.status, MarketingCaseStatus.published);
      expect(saved.liberadoEm, isNull);
      expect(saved.publicoAte, isNull);
      expect(outcome.publishedCase?.liberadoEm, isNull);
      expect(outcome.publishedCase?.status, MarketingCaseStatus.published);
    });

    test('plano pago sem metal não grava liberado_em', () async {
      final repo = _CaptureRepo();
      final container = _container(
        repo: repo,
        planoOverride: (ref) async => _paidBronze('u1'),
        seed: const [],
      );
      addTearDown(container.dispose);

      final publishing = _publishedCase('mkt-privado', visibilidade: 'bronze');
      final outcome = await container
          .read(marketingCasesProvider.notifier)
          .publishCaseDetailed(publishing, publicarParaOutros: false);

      expect(outcome.isSuccess, isTrue);
      expect(repo.lastSaved?.liberadoEm, isNull);
      expect(repo.lastSaved?.publicoAte, isNull);
      expect(repo.lastSaved?.status, MarketingCaseStatus.published);
    });

    test(
      'rascunho publicado com plano pago fica só no mapa do autor',
      () async {
        final repo = _CaptureRepo();
        final container = _container(
          repo: repo,
          planoOverride: (ref) async => _paidBronze('u1'),
          seed: const [],
        );
        addTearDown(container.dispose);

        final draft = _publishedCase(
          'mkt-draft',
          visibilidade: 'bronze',
        ).copyWith(status: MarketingCaseStatus.draft);
        final saved = await container
            .read(marketingCasesProvider.notifier)
            .publishDraft(draft);

        expect(saved, isNotNull);
        expect(saved!.status, MarketingCaseStatus.published);
        expect(saved.liberadoEm, isNull);
        expect(repo.lastSaved?.liberadoEm, isNull);
      },
    );

    test('fail-open de plano não grava liberado_em', () async {
      final repo = _CaptureRepo();
      final container = _container(
        repo: repo,
        planoOverride: (ref) async =>
            throw const PlanoCacheUnavailableException(expired: true),
        seed: const [],
      );
      addTearDown(container.dispose);

      final publishing = _publishedCase('mkt-skip');
      final outcome = await container
          .read(marketingCasesProvider.notifier)
          .publishCaseDetailed(publishing);

      expect(outcome.isSuccess, isTrue);
      expect(repo.lastSaved?.liberadoEm, isNull);
    });
  });
}

UserPlan _paidBronze(String userId) {
  return UserPlan(
    id: 'p-bronze',
    userId: userId,
    plano: PlanoTipo.bronze,
    origem: PlanoOrigem.pagamento,
    ativo: true,
    iniciouEm: DateTime.now(),
    expiraEm: DateTime.now().add(const Duration(days: 90)),
    criadoEm: DateTime.now(),
  );
}

ProviderContainer _container({
  required IMarketingCaseRepository repo,
  required Future<UserPlan> Function(Ref ref) planoOverride,
  required List<MarketingCase> seed,
}) {
  return ProviderContainer(
    overrides: [
      marketingCaseRepositoryProvider.overrideWithValue(repo),
      planoAtivoProvider.overrideWith(planoOverride),
      marketingCasesProvider.overrideWith((ref) {
        final sync = ref.watch(marketingSyncServiceProvider);
        return _RefMarketingCasesNotifier(ref, repo, sync, seed);
      }),
    ],
  );
}

const _liberadoEm = '2026-06-01T12:00:00.000Z';

MarketingCase _publishedCase(
  String id, {
  String visibilidade = 'ouro',
  String? liberadoEm,
}) {
  return MarketingCase.fromJson({
    'id': id,
    'tipo': 'resultado',
    'visibilidade': visibilidade,
    'lat': -10.2,
    'lng': -48.3,
    'localizacao_texto': 'Palmas, TO',
    'produtor_fazenda': 'Fazenda',
    'produto_utilizado': 'Produto',
    'status': MarketingCaseStatus.published.toValue(),
    'ativo': true,
    if (liberadoEm != null) 'liberado_em': liberadoEm,
    'criado_em': '2026-06-05T12:00:00.000Z',
    'atualizado_em': '2026-06-05T12:00:00.000Z',
    'sync_status': 'local_only',
  });
}

class _RefMarketingCasesNotifier extends MarketingCasesNotifier {
  _RefMarketingCasesNotifier(
    Ref ref,
    IMarketingCaseRepository repository,
    MarketingSyncService syncService,
    List<MarketingCase> seed,
  ) : super(repository, syncService, ref) {
    state = AsyncData(seed);
  }

  @override
  Future<void> load({bool forceSync = false}) async {}
}

class _RecordingRepo implements IMarketingCaseRepository {
  int saveCalls = 0;

  @override
  Future<MarketingCase> saveCase(MarketingCase marketingCase) async {
    saveCalls++;
    return marketingCase;
  }

  @override
  Future<List<MarketingCase>> fetchMarketingCases() async => const [];

  @override
  Future<List<MarketingCase>> getLocalCases() async => const [];

  @override
  Future<void> saveToCache(List<MarketingCase> cases) async {}

  @override
  Future<void> saveSingleToCache(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> saveAsDraft(MarketingCase marketingCase) async =>
      marketingCase;

  @override
  Future<MarketingCase> getById(String id) async => throw UnimplementedError();

  @override
  Future<void> updateCase(MarketingCase marketingCase) async {}

  @override
  Future<MarketingCase> softDelete(String id) async =>
      throw UnimplementedError();
}

class _CaptureRepo extends _RecordingRepo {
  MarketingCase? lastSaved;

  @override
  Future<MarketingCase> saveCase(MarketingCase marketingCase) async {
    lastSaved = marketingCase;
    return super.saveCase(marketingCase);
  }
}
