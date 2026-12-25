import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/ocorrencia_html_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const capa = 'https://fotos.test/capa.jpg';
  const segunda = 'https://fotos.test/segunda.jpg';
  final now = DateTime.utc(2026, 12, 25, 12, 29);

  Map<String, dynamic> ervasDaninhas({required String? fotoCapa}) => {
    'id': 'occ-galeria',
    'type': 'Média',
    'description': '',
    'category': 'daninhas',
    'status': 'draft',
    'created_at': now.toIso8601String(),
    'updated_at': now.toIso8601String(),
    'sync_status': 'local_only',
    'foto_base64': fotoCapa ?? '',
    'photo_path': fotoCapa,
    'fotos_categorias_json': jsonEncode({
      'daninhas': [capa, segunda],
    }),
  };

  int imagensCom(String html, String src) =>
      RegExp('<img[^>]*src="${RegExp.escape(src)}"').allMatches(html).length;

  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('a capa abre como Foto 1 e não se repete na galeria', () async {
    final html = await OcorrenciaHtmlRenderer.renderDetalhe(
      ervasDaninhas(fotoCapa: capa),
    );

    expect(imagensCom(html, capa), 1);
    expect(imagensCom(html, segunda), 1);
    expect(html, contains('Foto 2'));
    expect(html, isNot(contains('Foto 3')));
  });

  test('o grupo conta todas as fotos da categoria, capa incluída', () async {
    final html = await OcorrenciaHtmlRenderer.renderDetalhe(
      ervasDaninhas(fotoCapa: capa),
    );

    expect(html, contains('Ervas Daninhas · 2 fotos'));
  });

  test('sem capa, a galeria mostra todas as fotos', () async {
    final html = await OcorrenciaHtmlRenderer.renderDetalhe(
      ervasDaninhas(fotoCapa: null),
    );

    expect(imagensCom(html, capa), 1);
    expect(imagensCom(html, segunda), 1);
    expect(html, contains('Foto 1'));
    expect(html, contains('Foto 2'));
  });
}
