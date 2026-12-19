import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/opportunity_summary.dart';
import 'package:soloforte_app/modules/agenda/domain/entities/event.dart';
import 'package:soloforte_app/modules/agenda/domain/enums/event_status.dart';
import 'package:soloforte_app/modules/agenda/domain/enums/event_type.dart';
import 'package:soloforte_app/modules/agenda/domain/services/agenda_html_export_service.dart';

OpportunitySummary op(String nome, String unit, double ref, double area) =>
    OpportunitySummary(
      clientId: 'a',
      categoryId: nome,
      categoryName: nome,
      categoryColor: 0,
      referenceValuePerHa: ref,
      closedPercent: 40,
      areaHa: area,
      unit: unit,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('oportunidade não repete "por ha" e avisa o que falta', () async {
    final dia = DateTime(2026, 12, 19);
    final html = await AgendaHtmlExportService().export(
      events: [
        Event(
          id: 'e',
          tipo: EventType.values.first,
          clienteId: 'a',
          titulo: 'Visita',
          dataInicioPlanejada: dia,
          dataFimPlanejada: dia.add(const Duration(hours: 1)),
          status: EventStatus.agendado,
          createdAt: dia,
          updatedAt: dia,
        ),
      ],
      clientes: const {},
      fazendas: const {},
      oportunidades: {
        'a': [
          op('TA', r'R$/ha', 18, 750),
          op('Milho', 'Sacas 60k', 2, 750),
          op('Nutri', r'R$/ha', 0, 750),
        ],
      },
    );

    expect(html, contains(r'TA: 10,80 R$/ha pendente, 60,00% em aberto'));
    expect(html, contains('Milho: 1,20 Sacas 60k/ha pendente'));
    expect(html, contains('Nutri: falta informar o valor por hectare'));
    expect(html, isNot(contains('por ha,')));
  });
}
