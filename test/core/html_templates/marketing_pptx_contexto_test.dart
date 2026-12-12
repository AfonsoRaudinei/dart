import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/marketing_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/report_pptx_builder.dart';

Map<String, dynamic> _case(String tipo, {double? produtividade}) => {
  'tipo': tipo,
  'produtor_fazenda': 'Fazenda Teste',
  'produto_utilizado': 'Produto Alfa',
  'nome_vendedor': 'Maria Souza',
  'produtividade_valor': produtividade,
  'produtividade_unidade': 'sc/ha',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('pt_BR'));

  for (final tipo in ['antes_depois', 'avaliacao']) {
    test('$tipo: produtividade zerada fica oculta', () async {
      final zerada = await MarketingHtmlRenderer.render(
        _case(tipo, produtividade: 0),
      );
      expect(zerada, isNot(contains('>Produtividade<')));

      final medida = await MarketingHtmlRenderer.render(
        _case(tipo, produtividade: 62.5),
      );
      expect(medida, contains('>Produtividade<'));
    });
  }

  test('apresentação leva produto e responsável comercial', () async {
    final html = await MarketingHtmlRenderer.render(_case('antes_depois'));
    final bytes = await const ReportPptxBuilder().build(
      reportTitle: 'Case',
      html: html,
    );
    final capa = utf8.decode(
      ZipDecoder()
              .decodeBytes(bytes)
              .files
              .firstWhere((f) => f.name == 'ppt/slides/slide1.xml')
              .content
          as List<int>,
    );

    expect(capa, contains('Produto Alfa'));
    expect(capa, contains('Responsável comercial: Maria Souza'));
  });

  test('legenda da foto leva a cultura', () async {
    final html = await MarketingHtmlRenderer.render({
      ..._case('antes_depois'),
      'avaliacoes_json': jsonEncode([
        {
          'nome_lado_a': 'Testemunha',
          'cultura': 'Soja',
          'foto_lado_a_path': 'data:image/png;base64,iVBORw0KGgo=',
        },
      ]),
    });

    expect(html, contains('alt="Testemunha · Soja"'));
  });
}
