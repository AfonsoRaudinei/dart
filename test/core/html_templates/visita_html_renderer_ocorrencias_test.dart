import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/visita_html_renderer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  Future<String> renderWithOcorrencias(
    List<Map<String, dynamic>> ocorrencias,
  ) {
    return VisitaHtmlRenderer.render(
      relatorio: {
        'id': 'rel-ocorrencias',
        'status': 'pendente_revisao',
        'farmName': 'Fazenda',
        'periodStart': DateTime.utc(2026, 6, 3).toIso8601String(),
        'periodEnd': DateTime.utc(2026, 6, 3, 2).toIso8601String(),
        'talhoes': const [],
        'ocorrencias': ocorrencias,
        'monitoramentos': const [],
        'fotos': const [],
        'publicacoesRefs': const [],
      },
      agronomistNome: 'Agrônomo',
      clienteNome: 'Cliente',
      publicacoesTitulos: const {},
    );
  }

  test(
    'tipo gravado como categoria crua (ADR-047) vira rótulo legível',
    () async {
      final html = await renderWithOcorrencias([
        {
          'id': 'occ-1',
          'tipo': 'ervas_daninhas',
          'descricao': 'Banco de sementes',
          'registradaEm': DateTime.utc(2026, 6, 3, 10).toIso8601String(),
        },
        {
          'id': 'occ-2',
          'tipo': 'nodulos',
          'descricao': 'Boa nodulação',
          'registradaEm': DateTime.utc(2026, 6, 3, 11).toIso8601String(),
        },
      ]);

      expect(html, isNot(contains('ervas_daninhas')));
      expect(html, contains('Ervas Daninhas'));
      expect(html, isNot(contains('>nodulos<')));
      expect(html, contains('Nódulos'));
    },
  );

  test('tipo já legível (urgência) passa sem alteração', () async {
    final html = await renderWithOcorrencias([
      {
        'id': 'occ-1',
        'tipo': 'Média',
        'descricao': 'Teste',
        'registradaEm': DateTime.utc(2026, 6, 3, 10).toIso8601String(),
      },
    ]);

    expect(html, contains('>Média<'));
  });
}
