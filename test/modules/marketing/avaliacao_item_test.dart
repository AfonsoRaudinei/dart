import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/avaliacao_item.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/parametro_comparativo.dart';

void main() {
  graficoModoTests();
  group('AvaliacaoItem', () {
    test('vazia calcula media zero', () {
      const item = AvaliacaoItem(id: 'av-1', titulo: 'Avaliação 1');

      expect(item.mediaGanhoPercent, 0);
    });

    test('com 3 parametros calcula media correta', () {
      const item = AvaliacaoItem(
        id: 'av-1',
        titulo: 'Avaliação 1',
        parametros: [
          ParametroComparativo(
            id: 'p1',
            titulo: 'Número de Grãos',
            testemunha: 10,
            teste: 12,
          ),
          ParametroComparativo(
            id: 'p2',
            titulo: 'Vagens por Planta',
            testemunha: 38,
            teste: 47,
          ),
          ParametroComparativo(
            id: 'p3',
            titulo: 'Nota Visual',
            testemunha: 6,
            teste: 9,
          ),
        ],
      );

      expect(item.mediaGanhoPercent, closeTo(31.22, 0.01));
    });

    test('fotosExtras: round-trip, chave sempre presente, lixo ignorado', () {
      const item = AvaliacaoItem(
        id: 'av-1',
        titulo: 'Comparação 1',
        nomeLadoA: 'Plantio',
        fotoLadoAPath: 'https://f/1.jpg',
        fotosExtras: [(url: 'https://f/4.jpg', legenda: 'Florada')],
      );
      final volta = AvaliacaoItem.fromJson(item.toJson());
      expect(volta.fotosExtras, item.fotosExtras);
      expect(volta.fotos.map((f) => f.legenda), ['Plantio', 'Florada']);
      expect(volta.copyWith(titulo: 'X').fotosExtras, item.fotosExtras);

      const semExtras = AvaliacaoItem(id: 'av-2', titulo: 'B');
      expect(semExtras.toJson()['fotos_extras'], isEmpty);

      final lixo = AvaliacaoItem.fromJson({
        'fotos_extras': [
          1,
          {'url': ' '},
          {'url': 'https://f/5.jpg', 'legenda': 3},
        ],
      });
      expect(lixo.fotosExtras, [(url: 'https://f/5.jpg', legenda: '')]);
      expect(
        AvaliacaoItem.fromJson({'fotos_extras': 'x'}).fotosExtras,
        isEmpty,
      );
    });

    test('round-trip JSON simples preserva campos', () {
      const original = AvaliacaoItem(
        id: 'av-1',
        titulo: 'Avaliação 1',
        nomeLadoA: 'Testemunha',
        nomeLadoB: 'Produto A',
        cultura: 'Soja',
      );

      final restored = AvaliacaoItem.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.titulo, original.titulo);
      expect(restored.nomeLadoA, original.nomeLadoA);
      expect(restored.nomeLadoB, original.nomeLadoB);
      expect(restored.cultura, original.cultura);
      expect(restored.parametros, isEmpty);
    });

    test('round-trip JSON completo preserva parametros aninhados', () {
      const original = AvaliacaoItem(
        id: 'av-1',
        titulo: 'Avaliação 1',
        nomeLadoA: 'Testemunha',
        nomeLadoB: 'Produto A',
        fotoLadoAPath: 'a.jpg',
        fotoLadoBPath: 'b.jpg',
        observacoes: 'Boa diferença visual.',
        parametros: [
          ParametroComparativo(
            id: 'p1',
            titulo: 'Número de Grãos',
            testemunha: 10,
            teste: 12,
            unidade: 'grãos/vagem',
          ),
        ],
      );

      final restored = AvaliacaoItem.fromJson(original.toJson());

      expect(restored.fotoLadoAPath, 'a.jpg');
      expect(restored.fotoLadoBPath, 'b.jpg');
      expect(restored.nomeLadoC, isNull);
      expect(restored.fotoLadoCPath, isNull);
      expect(restored.observacoes, original.observacoes);
      expect(restored.parametros, hasLength(1));
      expect(restored.parametros.first.deltaPercent, 20);
    });

    test('chave ausente usa fallback e chave vazia permanece vazia', () {
      final ausente = AvaliacaoItem.fromJson(const {
        'id': 'av-1',
        'titulo': 'Avaliação 1',
      });

      expect(ausente.nomeLadoA, 'Lado A');
      expect(ausente.nomeLadoB, 'Lado B');
      expect(ausente.nomeLadoC, isNull);
      expect(ausente.fotoLadoCPath, isNull);

      final vazio = AvaliacaoItem.fromJson(const {
        'id': 'av-2',
        'titulo': 'Avaliação 2',
        'nome_lado_a': '',
        'nome_lado_b': '',
        'nome_lado_c': '',
        'foto_lado_c_path': 'c.jpg',
      });

      expect(vazio.nomeLadoA, isEmpty);
      expect(vazio.nomeLadoB, isEmpty);
      expect(vazio.nomeLadoC, isEmpty);
      expect(vazio.fotoLadoCPath, 'c.jpg');
    });

    test('fromJson sem chaves novas deixa data e coordenadas nulas', () {
      final item = AvaliacaoItem.fromJson(const {
        'id': 'av-1',
        'titulo': 'Avaliação 1',
      });

      expect(item.dataComparacao, isNull);
      expect(item.latitude, isNull);
      expect(item.longitude, isNull);
      expect(item.toJson().containsKey('data_comparacao'), isFalse);
      expect(item.toJson().containsKey('latitude'), isFalse);
      expect(item.toJson().containsKey('longitude'), isFalse);
    });

    test('fromJson com data ou coordenada inválida vira null', () {
      final item = AvaliacaoItem.fromJson(const {
        'id': 'av-1',
        'titulo': 'Avaliação 1',
        'data_comparacao': 'nao-e-data',
        'latitude': '',
        'longitude': 'abc',
      });

      expect(item.dataComparacao, isNull);
      expect(item.latitude, isNull);
      expect(item.longitude, isNull);
    });

    test('round-trip JSON preserva data e coordenadas', () {
      final original = AvaliacaoItem(
        id: 'av-1',
        titulo: 'Comparação 2',
        dataComparacao: DateTime.utc(2026, 3, 15, 12),
        latitude: -23.55,
        longitude: -46.63,
      );

      final json = original.toJson();
      expect(json['data_comparacao'], '2026-03-15T12:00:00.000Z');
      expect(json['latitude'], -23.55);
      expect(json['longitude'], -46.63);

      final restored = AvaliacaoItem.fromJson(json);
      expect(restored.dataComparacao, original.dataComparacao);
      expect(restored.latitude, original.latitude);
      expect(restored.longitude, original.longitude);
    });

    test('copyWith de fotoPinUrl preserva data e coordenadas', () {
      final original = AvaliacaoItem(
        id: 'av-1',
        titulo: 'Comparação 2',
        dataComparacao: DateTime.utc(2026, 4, 1),
        latitude: -10.1,
        longitude: -48.2,
      );

      final stamped = original.copyWith(
        fotoPinUrl: 'https://example.com/a.jpg',
      );

      expect(stamped.fotoPinUrl, 'https://example.com/a.jpg');
      expect(stamped.dataComparacao, original.dataComparacao);
      expect(stamped.latitude, original.latitude);
      expect(stamped.longitude, original.longitude);
    });
  });
}

void graficoModoTests() {
  group('grafico_modo', () {
    test('ausente = completo e não grava a chave', () {
      final item = AvaliacaoItem.fromJson({'id': 'x', 'titulo': 't'});
      expect(item.graficoIndividual, isFalse);
      expect(item.toJson().containsKey('grafico_modo'), isFalse);
    });

    test('individual faz ida e volta no JSON', () {
      final item = AvaliacaoItem.fromJson({
        'id': 'x',
        'titulo': 't',
        'grafico_modo': 'individual',
      });
      expect(item.graficoIndividual, isTrue);
      expect(item.toJson()['grafico_modo'], 'individual');
      expect(item.copyWith(titulo: 'u').graficoIndividual, isTrue);
    });
  });
}
