import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/ocorrencia_html_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> ocorrencia() => {
    'id': 'occ-pin',
    'type': 'Média',
    'description': 'Ferrugem',
    'category': 'doenca',
    'status': 'confirmed',
    'created_at': DateTime.utc(2026, 12, 1).toIso8601String(),
    'updated_at': DateTime.utc(2026, 12, 1).toIso8601String(),
    'sync_status': 'synced',
    'cliente_nome': 'Produtor',
    'fazenda_nome': 'Fazenda Sul',
    'talhao_nome': 'Talhão 7',
  };

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  test('um registro só continua na ficha, sem a sequência do pin', () async {
    final html = await OcorrenciaHtmlRenderer.renderDetalhe(ocorrencia());

    expect(html, contains('Ficha técnica'));
    expect(html, contains('Ferrugem'));
    expect(html, isNot(contains('Sequência deste pin')));
    expect(html, isNot(contains('registro_unico')));
    expect(html, isNot(contains(RegExp(r'\{\{[^}]+\}\}'))));
  });

  test('dois registros do mesmo pin entram no mesmo relatório', () async {
    final data = ocorrencia()
      ..['sequencia_pin'] =
          '<section class="sf-section">'
          '<h2>Registro 1 · 01/12/2026</h2><p>Ferrugem</p>'
          '</section>'
          '<section class="sf-section">'
          '<h2>Registro 2 · 10/12/2026</h2><p>Avançou</p>'
          '</section>';

    final html = await OcorrenciaHtmlRenderer.renderDetalhe(data);

    expect(html, contains('Sequência deste pin'));
    expect(html, contains('Registro 1 · 01/12/2026'));
    expect(html, contains('Registro 2 · 10/12/2026'));
    expect(html, contains('Avançou'));
    expect(html, isNot(contains('Ficha técnica')));
    expect(html, isNot(contains('sequencia_pin')));
    expect(html, isNot(contains(RegExp(r'\{\{[^}]+\}\}'))));
  });
}
