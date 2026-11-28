import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/ui/screens/map/layers/linked_field_mirror.dart';

void main() {
  const geometry = '''
{"type":"Polygon","coordinates":[[[ -48.1,-10.1 ],[ -48.0,-10.1 ],[ -48.0,-10.0 ],[ -48.1,-10.1 ]]]}
''';

  ProducerLinkedClient client({bool shareFields = true}) {
    return ProducerLinkedClient(
      link: ProducerClientLink(
        id: 'link-1',
        consultorUserId: 'consultor-1',
        clientId: 'client-jonathan',
        producerUserId: 'producer-1',
        status: 'active',
        expiresAt: DateTime.utc(2026, 11, 14),
        usedAt: DateTime.utc(2026, 11, 14),
        createdAt: DateTime.utc(2026, 11, 14),
        updatedAt: DateTime.utc(2026, 11, 14),
        share: ProducerShareSelection(fields: shareFields),
      ),
      name: 'Jonathan',
      phone: null,
      email: null,
      city: 'Pium',
      state: 'TO',
      farms: const [
        ProducerLinkedFarm(
          id: 'farm-tv',
          name: 'Terra Viva',
          city: 'Pium',
          state: 'TO',
          areaHa: 200,
          fields: [
            ProducerLinkedField(
              id: 'field-1',
              name: 'Talhão 1',
              areaHa: 94.8,
              geometryJson: geometry,
            ),
          ],
        ),
      ],
      reports: const [],
    );
  }

  test('lista pede o talhão e a cópia do mapa usa o id vinc_', () {
    final selection = linkedFieldSelectionFromClients(
      clients: [client()],
      fieldId: 'field-1',
    );

    expect(selection?.sourceId, 'field-1');
    expect(selection?.farmId, 'farm-tv');
    expect(selection?.feature.id, 'vinc_field-1');
    expect(selection?.feature.properties.subtipo, 'vinculo_leitura');
  });

  test('sem compartilhar talhão a lista não seleciona a cópia', () {
    final selection = linkedFieldSelectionFromClients(
      clients: [client(shareFields: false)],
      fieldId: 'field-1',
    );

    expect(selection, isNull);
  });
}
