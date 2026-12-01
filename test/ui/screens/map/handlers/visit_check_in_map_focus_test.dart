import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/agronomic_models.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/providers/field_providers.dart';
import 'package:soloforte_app/modules/consultoria/occurrences/domain/occurrence.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/ui/screens/map/handlers/visit_check_in_map_focus.dart';
import 'package:soloforte_app/ui/screens/map/handlers/visit_check_in_talhoes.dart';

void main() {
  group('visitCheckInNavigateToAreaEnabled', () {
    test('false sem produtor', () {
      expect(
        visitCheckInNavigateToAreaEnabled(
          clientId: null,
          farmId: 'f1',
          talhaoId: null,
        ),
        isFalse,
      );
    });

    test('true só produtor (permite buscar por desenhos/ocorrências)', () {
      expect(
        visitCheckInNavigateToAreaEnabled(
          clientId: 'c1',
          farmId: null,
          talhaoId: null,
        ),
        isTrue,
      );
    });

    test('true com fazenda', () {
      expect(
        visitCheckInNavigateToAreaEnabled(
          clientId: 'c1',
          farmId: 'f1',
          talhaoId: null,
        ),
        isTrue,
      );
    });

    test('true com talhão', () {
      expect(
        visitCheckInNavigateToAreaEnabled(
          clientId: 'c1',
          farmId: null,
          talhaoId: 't1',
        ),
        isTrue,
      );
    });
  });

  group('visitCheckInMapFocusSamplePoints', () {
    Talhao talhao(String id, Map<String, dynamic>? geometry) => Talhao(
      id: id,
      name: id,
      areaHa: 1,
      crop: 'Soja',
      harvest: '2024/2025',
      geometry: geometry,
    );

    const square = {
      'type': 'Polygon',
      'coordinates': [
        [
          [-47.0, -15.0],
          [-47.01, -15.0],
          [-47.01, -15.01],
          [-47.0, -15.01],
          [-47.0, -15.0],
        ],
      ],
    };

    test('talhão específico com geometria', () {
      final fields = [talhao('t1', square), talhao('t2', null)];
      final points = visitCheckInMapFocusSamplePoints(
        farmFields: fields,
        talhaoId: 't1',
      );
      expect(points, isNotEmpty);
      expect(points.first, isA<LatLng>());
    });

    test('talhão inexistente retorna vazio', () {
      final points = visitCheckInMapFocusSamplePoints(
        farmFields: [talhao('t1', square)],
        talhaoId: 'missing',
      );
      expect(points, isEmpty);
    });

    test('fazenda inteira agrega talhões com geometria', () {
      final fields = [talhao('t1', square), talhao('t2', null)];
      final points = visitCheckInMapFocusSamplePoints(
        farmFields: fields,
        talhaoId: null,
      );
      expect(points.length, greaterThan(4));
    });

    test('sem geometria retorna vazio', () {
      final points = visitCheckInMapFocusSamplePoints(
        farmFields: [talhao('t1', null)],
        talhaoId: null,
      );
      expect(points, isEmpty);
    });
  });

  group('visitCheckInMapFocusPointsFromLinked', () {
    const square = [
      LatLng(-15, -47),
      LatLng(-15, -47.01),
      LatLng(-15.01, -47.01),
      LatLng(-15.01, -47),
    ];

    test('fazenda usa polígono desenhado no mapa', () {
      const fields = [
        FarmLinkedFieldSummary(
          id: 'cadastro',
          name: 'Sem contorno',
          areaHa: 1,
          source: FarmLinkedFieldSource.field,
        ),
        FarmLinkedFieldSummary(
          id: 'drawing-1',
          name: 'Talhão do mapa',
          areaHa: 12,
          source: FarmLinkedFieldSource.drawing,
          boundsVertices: square,
        ),
      ];

      final points = visitCheckInMapFocusPointsFromLinked(
        fields: fields,
        talhaoId: null,
      );
      expect(points, square);
    });

    test('talhão sem contorno enquadra os polígonos da fazenda', () {
      const fields = [
        FarmLinkedFieldSummary(
          id: 't1',
          name: 'Cadastro',
          areaHa: 1,
          source: FarmLinkedFieldSource.field,
        ),
        FarmLinkedFieldSummary(
          id: 'drawing-1',
          name: 'Mapa',
          areaHa: 12,
          source: FarmLinkedFieldSource.drawing,
          boundsVertices: square,
        ),
      ];

      final points = visitCheckInMapFocusPointsFromLinked(
        fields: fields,
        talhaoId: 't1',
      );
      expect(points, square);
    });

    test('cadastro com geometria sem desenho não bloqueia fallback', () {
      const fields = [
        FarmLinkedFieldSummary(
          id: 't1',
          name: 'Cadastro com KML',
          areaHa: 1,
          source: FarmLinkedFieldSource.field,
          boundsVertices: square,
        ),
      ];

      final points = visitCheckInMapFocusPointsFromLinked(
        fields: fields,
        talhaoId: null,
      );
      expect(points, isEmpty);
    });
  });

  group('visitCheckInMapFocusPointsFromOccurrences', () {
    test('usa lat/long das ocorrências do produtor', () {
      final points = visitCheckInMapFocusPointsFromOccurrences([
        Occurrence(
          id: 'o1',
          type: 'doenca',
          description: 'Teste',
          lat: -15.5,
          long: -47.5,
          clientId: 'c1',
          createdAt: DateTime.utc(2026, 1, 1),
        ),
        Occurrence(
          id: 'o2',
          type: 'insetos',
          description: 'Sem coords',
          clientId: 'c1',
          createdAt: DateTime.utc(2026, 1, 2),
        ),
      ]);
      expect(points, [const LatLng(-15.5, -47.5)]);
    });
  });

  group('visita no cliente compartilhado', () {
    const square =
        '{"type":"Polygon","coordinates":[[[-47.0,-15.0],[-47.01,-15.0],[-47.01,-15.01],[-47.0,-15.01],[-47.0,-15.0]]]}';

    ProducerLinkedClient client({bool fields = true, String? geometry}) {
      final now = DateTime.utc(2026, 11, 30);
      return ProducerLinkedClient(
        link: ProducerClientLink(
          id: 'link',
          consultorUserId: 'dono',
          clientId: 'jonathan',
          producerUserId: 'recebe',
          status: 'active',
          expiresAt: now,
          usedAt: now,
          createdAt: now,
          updatedAt: now,
          share: ProducerShareSelection(fields: fields),
        ),
        name: 'JONATHAN PEREIRA DOS SANTOS',
        phone: null,
        email: null,
        city: 'Pium',
        state: 'TO',
        farms: [
          ProducerLinkedFarm(
            id: 'farm-1',
            name: 'Fazenda Pium',
            city: 'Pium',
            state: 'TO',
            areaHa: 12,
            fields: [
              ProducerLinkedField(
                id: 'field-1',
                name: 'Talhão Norte',
                areaHa: 8,
                geometryJson: geometry,
              ),
              const ProducerLinkedField(
                id: 'field-2',
                name: 'Talhão Sul',
                areaHa: 4,
              ),
            ],
          ),
          ProducerLinkedFarm(
            id: 'farm-2',
            name: 'Outra',
            city: null,
            state: null,
            areaHa: 1,
            fields: [
              ProducerLinkedField(
                id: 'field-3',
                name: 'Longe',
                areaHa: 1,
                geometryJson: geometry,
              ),
            ],
          ),
        ],
        reports: const [],
      );
    }

    test('enquadra o talhão compartilhado sem desenho local', () {
      final points = visitCheckInMapFocusPointsFromSharedClients(
        clients: [client(geometry: square)],
        clientId: 'jonathan',
        farmId: 'farm-1',
        talhaoId: 'field-1',
      );
      expect(points, isNotEmpty);
      expect(points.first.latitude, -15);
    });

    test('fazenda escolhida não puxa o contorno da outra', () {
      const south =
          '{"type":"Polygon","coordinates":[[[-47.0,-16.0],[-47.01,-16.0],[-47.01,-16.01],[-47.0,-16.01],[-47.0,-16.0]]]}';
      final linked = client(geometry: square);
      final withSouth = ProducerLinkedClient(
        link: linked.link,
        name: linked.name,
        phone: linked.phone,
        email: linked.email,
        city: linked.city,
        state: linked.state,
        farms: [
          linked.farms.first,
          const ProducerLinkedFarm(
            id: 'farm-2',
            name: 'Outra',
            city: null,
            state: null,
            areaHa: 1,
            fields: [
              ProducerLinkedField(
                id: 'field-3',
                name: 'Longe',
                areaHa: 1,
                geometryJson: south,
              ),
            ],
          ),
        ],
        reports: const [],
      );
      final points = visitCheckInMapFocusPointsFromSharedClients(
        clients: [withSouth],
        clientId: 'jonathan',
        farmId: 'farm-1',
        talhaoId: null,
      );
      final other = visitCheckInMapFocusPointsFromSharedClients(
        clients: [withSouth],
        clientId: 'jonathan',
        farmId: 'farm-2',
        talhaoId: 'field-3',
      );
      expect(points.first.latitude, closeTo(-15, 0.001));
      expect(other.first.latitude, closeTo(-16, 0.001));
    });

    test('sem talhões liberados não há câmera', () {
      final points = visitCheckInMapFocusPointsFromSharedClients(
        clients: [client(fields: false, geometry: square)],
        clientId: 'jonathan',
        farmId: 'farm-1',
        talhaoId: null,
      );
      expect(points, isEmpty);
    });

    test('cópia vinc_ entra com o id do dono e sem condição', () {
      final mirror = visitTalhaoCheckInIdentity(
        fieldId: 'vinc_field-1__parte_2',
        isDrawing: true,
      );
      expect(mirror.id, 'field-1__parte_2');
      expect(mirror.canRate, isFalse);

      final own = visitTalhaoCheckInIdentity(
        fieldId: 'field-own',
        isDrawing: true,
      );
      expect(own.id, 'field-own');
      expect(own.canRate, isTrue);
    });

    test('talhão de leitura entra na lista e não recebe condição', () {
      final options = visitTalhaoOptionsFromSharedFarms([
        client(geometry: square),
      ], 'farm-1');
      expect(options.map((item) => item.id), ['field-1', 'field-2']);
      expect(options.every((item) => item.canRate == false), isTrue);
      expect(options.first.centroid, isNotNull);
    });
  });
}
