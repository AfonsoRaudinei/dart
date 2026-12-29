import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/ui/components/map/campo_teste_sheet.dart';

void main() {
  final now = DateTime.utc(2026, 12, 29);
  // Anel em [lng, lat]: cobre lat -11..-10 e lng -49..-48.
  const anel = <List<double>>[
    [-49.0, -11.0],
    [-48.0, -11.0],
    [-48.0, -10.0],
    [-49.0, -10.0],
    [-49.0, -11.0],
  ];
  final teste = DrawingFeature(
    id: 'teste-1',
    geometry: DrawingPolygon(coordinates: const [anel]),
    properties: DrawingProperties(
      nome: 'Teste',
      tipo: DrawingType.teste,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.aprovado,
      autorId: 'u',
      autorTipo: AuthorType.consultor,
      areaHa: 1,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.synced,
    ),
  );

  MarketingCase caso(
    String id, {
    double lat = -10.5,
    double lng = -48.5,
    String? drawingId,
    DateTime? data,
  }) => MarketingCase(
    id: id,
    tipo: CaseTipo.avaliacao,
    visibilidade: PlanoMarketing.bronze,
    lat: lat,
    lng: lng,
    localizacaoTexto: 'x',
    produtorFazenda: 'f',
    produtoUtilizado: 'p',
    drawingId: drawingId,
    dataCase: data,
    criadoEm: now,
    atualizadoEm: now,
  );

  test('liga por drawing_id e, sem vínculo, pela posição do pin', () {
    final lista = avaliacoesDoTeste([
      caso('por-id', drawingId: 'teste-1', lat: 0, lng: 0),
      caso('por-posicao'),
      caso('fora', lat: -5, lng: -40),
    ], teste);

    expect(lista.map((c) => c.id), unorderedEquals(['por-id', 'por-posicao']));
  });

  test('caso ligado a outro desenho não entra por posição', () {
    final lista = avaliacoesDoTeste([
      caso('outro', drawingId: 'teste-2'),
    ], teste);

    expect(lista, isEmpty);
  });

  test('ordem cronológica', () {
    final lista = avaliacoesDoTeste([
      caso('novo', data: DateTime.utc(2026, 12, 20)),
      caso('antigo', data: DateTime.utc(2026, 12, 1)),
    ], teste);

    expect(lista.map((c) => c.id), ['antigo', 'novo']);
  });

  group('título e resumo', () {
    MarketingCase comProduto(String produto) => MarketingCase(
      id: produto,
      tipo: CaseTipo.avaliacao,
      visibilidade: PlanoMarketing.bronze,
      lat: 0,
      lng: 0,
      localizacaoTexto: 'x',
      produtorFazenda: 'f',
      produtoUtilizado: produto,
      criadoEm: now,
      atualizadoEm: now,
    );

    test('título usa o produto; vários produtos viram "A +N"', () {
      expect(tituloDoTeste([comProduto('Spheric')], 'Teste'), 'Spheric');
      expect(
        tituloDoTeste([comProduto('A'), comProduto('B'), comProduto('A')], 'x'),
        'A +1',
      );
    });

    test('sem avaliações cai no nome do desenho ou "Campo de teste"', () {
      expect(tituloDoTeste(const [], 'Teste'), 'Campo de teste');
      expect(tituloDoTeste(const [], 'Gleba Norte'), 'Gleba Norte');
    });

    test('sem parâmetros não há ganho médio', () {
      expect(ganhoMedioDoTeste([comProduto('A')]), isNull);
    });

    test('formatGanho usa vírgula e sinal', () {
      expect(formatGanho(39), '+39,0%');
      expect(formatGanho(-2.55), '-2,5%');
    });
  });
}
