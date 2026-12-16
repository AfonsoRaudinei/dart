import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/data/repositories/marketing_case_repository_impl.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/roi_bloco.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/domain/story_linhas_publicacao.dart';

const _forbiddenRemoteKeys = <String>{
  'avaliacoes',
  'description',
  'product',
  'culture',
  'latitude',
  'longitude',
  'photo_url',
  'created_at',
  'updated_at',
  'deleted_at',
  'roi_data',
};

MarketingCase _filledCase({
  String? clientId,
  bool withNullClientId = false,
  DateTime? deletadoEm,
  String produtoUtilizado = 'Produto Y',
}) {
  final now = DateTime.utc(2026, 3, 15, 12);
  return MarketingCase(
    id: 'mkt-remote-row-1',
    tipo: CaseTipo.resultado,
    visibilidade: PlanoMarketing.ouro,
    lat: -15.78,
    lng: -47.93,
    localizacaoTexto: 'Brasília, DF',
    produtorFazenda: 'Fazenda Teste',
    produtoUtilizado: produtoUtilizado,
    dataCase: DateTime.utc(2026, 3, 15),
    prodSemProduto: 40.0,
    prodComProduto: 55.0,
    clientId: withNullClientId ? null : (clientId ?? 'client-abc'),
    avaliacoesJson: '[{"id":"av-1"}]',
    conclusaoTecnica: 'Ganho consistente',
    roi: const RoiBloco(investimento: 100, retorno: 250, roiCalculado: 150),
    criadoEm: now,
    atualizadoEm: now,
    deletadoEm: deletadoEm,
  );
}

void main() {
  test(
    'toRemoteRow envia só colunas do live, sem aliases EN nem nested avaliacoes',
    () {
      final row = MarketingCaseRepositoryImpl.toRemoteRow(
        _filledCase(),
        userId: 'user-1',
        syncStatus: 'synced',
      );

      expect(row['tipo'], 'resultado');
      expect(row['lat'], -15.78);
      expect(row['user_id'], 'user-1');
      expect(row['data_case'], isNotNull);
      expect(row['prod_sem_produto'], 40.0);
      expect(row['conclusao_tecnica'], 'Ganho consistente');
      expect(row['client_id'], 'client-abc');
      expect(row['roi_investimento'], 100);
      expect(row['avaliacoes_json'], '[{"id":"av-1"}]');
      expect(row['title'], 'Produto Y');
      expect(row['visibility'], 'ouro');

      for (final key in _forbiddenRemoteKeys) {
        expect(row.containsKey(key), isFalse, reason: 'chave proibida: $key');
      }

      expect(
        row.keys.every(MarketingCaseRepositoryImpl.remoteColumns.contains),
        isTrue,
      );

      expect(row.containsKey('deletado_em'), isTrue);
      expect(row['deletado_em'], isNull);
      expect(row.containsKey('fazenda_nome'), isTrue);
      expect(row['fazenda_nome'], isNull);
      expect(row.containsKey('drawing_id'), isFalse);
    },
  );

  test('toRemoteRow envia fazenda_nome digitada e null quando vazia', () {
    final comFazenda = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase().copyWith(fazendaNome: 'Fazenda Sul'),
      userId: 'user-1',
      syncStatus: 'synced',
    );
    expect(comFazenda['fazenda_nome'], 'Fazenda Sul');

    final semFazenda = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase(),
      userId: 'user-1',
      syncStatus: 'synced',
    );
    expect(semFazenda.containsKey('fazenda_nome'), isTrue);
    expect(semFazenda['fazenda_nome'], isNull);

    final restored = MarketingCase.fromJson(_filledCase().toJson());
    expect(restored.fazendaNome, isNull);
  });

  test('toRemoteRow envia drawing_id do campo de teste', () {
    final row = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase().copyWith(drawingId: 'draw-teste-1'),
      userId: 'user-1',
      syncStatus: 'synced',
    );
    expect(row['drawing_id'], 'draw-teste-1');
    final restored = MarketingCase.fromJson({
      ..._filledCase().toJson(),
      'drawing_id': 'draw-teste-1',
      'criado_em': _filledCase().criadoEm.toIso8601String(),
      'atualizado_em': _filledCase().atualizadoEm.toIso8601String(),
    });
    expect(restored.drawingId, 'draw-teste-1');
  });

  test('toRemoteRow preserva client_id null para limpar no upsert', () {
    final row = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase(withNullClientId: true),
      userId: 'user-1',
      syncStatus: 'synced',
    );
    expect(row.containsKey('client_id'), isTrue);
    expect(row['client_id'], isNull);
  });

  test('toRemoteRow omite client_id vazio ou só whitespace', () {
    final empty = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase(clientId: ''),
      userId: 'user-1',
      syncStatus: 'synced',
    );
    expect(empty.containsKey('client_id'), isFalse);

    final whitespace = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase(clientId: '   '),
      userId: 'user-1',
      syncStatus: 'synced',
    );
    expect(whitespace.containsKey('client_id'), isFalse);
  });

  test(
    'toRemoteRow usa produtor_fazenda como title se produto_utilizado vazio',
    () {
      final row = MarketingCaseRepositoryImpl.toRemoteRow(
        _filledCase(produtoUtilizado: ''),
        userId: 'user-1',
        syncStatus: 'synced',
      );
      expect(row['title'], 'Fazenda Teste');
      expect(row['visibility'], 'ouro');
    },
  );

  test('toRemoteRow preserva liberado_em e publico_ate em ISO8601', () {
    final liberado = DateTime.utc(2026, 6, 1, 14, 30);
    final publicoAte = DateTime.utc(2026, 12, 1, 14, 30);
    final marketingCase = _filledCase().copyWith(
      liberadoEm: liberado,
      publicoAte: publicoAte,
    );

    final row = MarketingCaseRepositoryImpl.toRemoteRow(
      marketingCase,
      userId: 'user-1',
      syncStatus: 'synced',
    );

    expect(row['liberado_em'], liberado.toIso8601String());
    expect(row['publico_ate'], publicoAte.toIso8601String());
    expect(row.containsKey('story_linhas_json'), isTrue);
    expect(row['story_linhas_json'], isNull);
    expect(
      MarketingCaseRepositoryImpl.remoteColumns.contains('liberado_em'),
      isTrue,
    );
    expect(
      MarketingCaseRepositoryImpl.remoteColumns.contains('publico_ate'),
      isTrue,
    );
  });

  test(
    'toRemoteRow envia janela pública null ao desligar o metal na edição',
    () {
      final liberado = DateTime.utc(2026, 6, 1, 14, 30);
      final publicoAte = DateTime.utc(2026, 12, 1, 14, 30);
      final semMetal = _filledCase()
          .copyWith(liberadoEm: liberado, publicoAte: publicoAte)
          .copyWith(clearLiberadoEm: true, clearPublicoAte: true);

      final row = MarketingCaseRepositoryImpl.toRemoteRow(
        semMetal,
        userId: 'user-1',
        syncStatus: 'synced',
      );

      expect(row.containsKey('liberado_em'), isTrue);
      expect(row['liberado_em'], isNull);
      expect(row.containsKey('publico_ate'), isTrue);
      expect(row['publico_ate'], isNull);
    },
  );

  test(
    'toRemoteRow de resultado com linhas padrão envia story_linhas_json null',
    () {
      final row = MarketingCaseRepositoryImpl.toRemoteRow(
        _filledCase(),
        userId: 'user-1',
        syncStatus: 'synced',
      );

      expect(
        MarketingCaseRepositoryImpl.remoteColumns.contains('story_linhas_json'),
        isTrue,
      );
      expect(row.containsKey('story_linhas_json'), isTrue);
      expect(row['story_linhas_json'], isNull);
    },
  );

  test('toRemoteRow com ganho desligado envia só essa chave no JSON', () {
    final row = MarketingCaseRepositoryImpl.toRemoteRow(
      _filledCase().copyWith(
        storyLinhas: const StoryLinhasPublicacao(ganho: false),
      ),
      userId: 'user-1',
      syncStatus: 'synced',
    );

    expect(row['story_linhas_json'], '{"ganho":false}');
  });
}
