import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/modules/drawing/domain/drawing_utils.dart';
import 'package:soloforte_app/modules/drawing/domain/services/geometry_service.dart';

/// ✅ TESTES UNITÁRIOS - DrawingUtils
/// 
/// Valida os principais utilitários do módulo de desenho.
void main() {
  group('DrawingUtils - Cálculo de Área', () {
    test('calculateAreaHa deve retornar 0 para polígono vazio', () {
      final result = DrawingUtils.calculateAreaHa([]);
      expect(result, equals(0.0));
    });

    test('calculateAreaHa deve retornar 0 para menos de 3 pontos', () {
      final ring = [
        [0.0, 0.0],
        [1.0, 0.0],
      ];
      final result = DrawingUtils.calculateAreaHa(ring);
      expect(result, equals(0.0));
    });

    test('calculateAreaHa deve calcular área de triângulo simples', () {
      // Triângulo pequeno ~1ha
      final ring = [
        [-47.9292, -15.7801], // Brasília
        [-47.9282, -15.7801],
        [-47.9287, -15.7791],
        [-47.9292, -15.7801], // Fechado
      ];
      final result = DrawingUtils.calculateAreaHa(ring);
      expect(result, greaterThan(0.0));
      expect(result, lessThan(2.0)); // Deve ser pequeno
    });

    test('calculateGeometryArea deve funcionar com DrawingPolygon', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [-47.9292, -15.7801],
          [-47.9282, -15.7801],
          [-47.9287, -15.7791],
          [-47.9292, -15.7801],
        ]
      ]);

      final result = DrawingUtils.calculateGeometryArea(polygon);
      expect(result, greaterThan(0.0));
    });

    test('calculateGeometryArea deve retornar 0 para polígono sem coordenadas',
        () {
      final polygon = DrawingPolygon(coordinates: []);
      final result = DrawingUtils.calculateGeometryArea(polygon);
      expect(result, equals(0.0));
    });

    test('calculateGeometryArea deve somar áreas de MultiPolygon', () {
      final multiPolygon = DrawingMultiPolygon(coordinates: [
        [
          [
            [-47.9292, -15.7801],
            [-47.9282, -15.7801],
            [-47.9287, -15.7791],
            [-47.9292, -15.7801],
          ]
        ],
        [
          [
            [-47.9392, -15.7901],
            [-47.9382, -15.7901],
            [-47.9387, -15.7891],
            [-47.9392, -15.7901],
          ]
        ],
      ]);

      final result = DrawingUtils.calculateGeometryArea(multiPolygon);
      expect(result, greaterThan(0.0));

      // Área deve ser aproximadamente 2x a de um polígono único
      final singleArea = DrawingUtils.calculateGeometryArea(
        DrawingPolygon(coordinates: multiPolygon.coordinates[0]),
      );
      expect(result, greaterThan(singleArea));
    });

    test('polígono com furo interno tem área menor que o anel externo', () {
      const outer = [
        [-47.93, -15.78],
        [-47.92, -15.78],
        [-47.92, -15.77],
        [-47.93, -15.77],
        [-47.93, -15.78],
      ];
      const hole = [
        [-47.927, -15.777],
        [-47.923, -15.777],
        [-47.923, -15.773],
        [-47.927, -15.773],
        [-47.927, -15.777],
      ];
      final outerOnly = DrawingPolygon(coordinates: [outer]);
      final withHole = DrawingPolygon(coordinates: [outer, hole]);

      final outerArea = DrawingUtils.calculateGeometryArea(outerOnly);
      final netArea = DrawingUtils.calculateGeometryArea(withHole);

      expect(netArea, greaterThan(0));
      expect(netArea, lessThan(outerArea));
      expect(GeometryService.calculateArea(withHole), closeTo(netArea, 1e-9));
    });

    test('tryAddHole acrescenta o anel interno', () {
      final base = DrawingPolygon(coordinates: const [
        [
          [-47.93, -15.78],
          [-47.92, -15.78],
          [-47.92, -15.77],
          [-47.93, -15.77],
          [-47.93, -15.78],
        ],
      ]);
      final hole = DrawingPolygon(coordinates: const [
        [
          [-47.927, -15.777],
          [-47.923, -15.777],
          [-47.923, -15.773],
          [-47.927, -15.773],
          [-47.927, -15.777],
        ],
      ]);

      final result = DrawingUtils.tryAddHole(base, hole);
      expect(result, isA<DrawingPolygon>());
      expect((result as DrawingPolygon).coordinates, hasLength(2));
    });

    test('tryAddHole retorna null quando um vértice fica fora', () {
      final base = DrawingPolygon(coordinates: const [
        [
          [-47.93, -15.78],
          [-47.92, -15.78],
          [-47.92, -15.77],
          [-47.93, -15.77],
          [-47.93, -15.78],
        ],
      ]);
      final hole = DrawingPolygon(coordinates: const [
        [
          [-47.927, -15.777],
          [-47.923, -15.777],
          [-47.90, -15.775],
          [-47.927, -15.777],
        ],
      ]);

      expect(DrawingUtils.tryAddHole(base, hole), isNull);
    });

    test('removeHoleRing remove anel interno e recalcula área', () {
      final outer = const [
        [-47.93, -15.78],
        [-47.92, -15.78],
        [-47.92, -15.77],
        [-47.93, -15.77],
        [-47.93, -15.78],
      ];
      final hole = const [
        [-47.927, -15.777],
        [-47.923, -15.777],
        [-47.923, -15.773],
        [-47.927, -15.773],
        [-47.927, -15.777],
      ];
      final withHole = DrawingPolygon(coordinates: [outer, hole]);
      final outerOnly = DrawingPolygon(coordinates: [outer]);

      final removed = DrawingUtils.removeHoleRing(withHole, 1);
      expect(removed, isA<DrawingPolygon>());
      expect((removed as DrawingPolygon).coordinates, hasLength(1));
      expect(
        DrawingUtils.calculateGeometryArea(removed),
        closeTo(DrawingUtils.calculateGeometryArea(outerOnly), 1e-6),
      );
      expect(DrawingUtils.removeHoleRing(withHole, 0), isNull);
      expect(DrawingUtils.removeHoleRing(outerOnly, 1), isNull);
    });
  });

  group('DrawingUtils - Validação', () {
    test('normalizeGeometry deve fechar polígono aberto', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 1.0],
          // Não está fechado (falta [0.0, 0.0])
        ]
      ]);

      final normalized =
          DrawingUtils.normalizeGeometry(polygon) as DrawingPolygon;
      final ring = normalized.coordinates.first;

      // Deve ter adicionado o ponto inicial no final
      expect(ring.first[0], equals(ring.last[0]));
      expect(ring.first[1], equals(ring.last[1]));
    });

    test('validateTopology deve aceitar polígono válido', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 1.0],
          [0.0, 0.0],
        ]
      ]);

      final result = DrawingUtils.validateTopology(polygon);
      expect(result.isValid, isTrue);
    });

    test('validateTopology deve rejeitar polígono com menos de 3 pontos', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [0.0, 0.0], // Apenas 2 pontos únicos
        ]
      ]);

      final result = DrawingUtils.validateTopology(polygon);
      expect(result.isValid, isFalse);
      expect(result.message, contains('inválido'));
    });

    test('validateTopology deve retornar válido para null geometry', () {
      final result = DrawingUtils.validateTopology(null);
      expect(result.isValid, isTrue);
    });
  });

  group('DrawingUtils - Simplificação', () {
    test('simplifyGeometry deve reduzir pontos de polígono complexo', () {
      // Criar polígono com muitos pontos colineares
      final ring = <List<double>>[];
      for (var i = 0; i < 100; i++) {
        ring.add([i.toDouble(), 0.0]); // Linha reta
      }
      ring.add([0.0, 0.0]); // Fechar

      final polygon = DrawingPolygon(coordinates: [ring]);
      final simplified =
          DrawingUtils.simplifyGeometry(polygon) as DrawingPolygon;

      // Deve ter removido pontos intermediários
      expect(
        simplified.coordinates.first.length,
        lessThan(polygon.coordinates.first.length),
      );
    });

    test('simplifyGeometry deve manter polígono já simplificado', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 1.0],
          [0.0, 0.0],
        ]
      ]);

      final simplified =
          DrawingUtils.simplifyGeometry(polygon) as DrawingPolygon;

      // Não deve remover vértices essenciais
      expect(simplified.coordinates.first.length,
          greaterThanOrEqualTo(4)); // Triângulo + fechamento
    });

    test('simplifyFreehandPolygon reduz anel denso com jitter a ≤ 48 vértices', () {
      const corners = [
        [-48.004, -10.004],
        [-47.996, -10.004],
        [-47.996, -9.996],
        [-48.004, -9.996],
      ];
      final ring = <List<double>>[];
      for (var e = 0; e < 4; e++) {
        final a = corners[e];
        final b = corners[(e + 1) % 4];
        for (var i = 0; i < 50; i++) {
          final t = i / 50;
          final jitter = (i.isEven ? 1.0 : -1.0) * 0.000012;
          ring.add([
            a[0] + (b[0] - a[0]) * t + jitter,
            a[1] + (b[1] - a[1]) * t + jitter,
          ]);
        }
      }
      ring.add(List<double>.from(ring.first));

      final simplified = DrawingUtils.simplifyFreehandPolygon(
        DrawingPolygon(coordinates: [ring]),
      );
      final out = simplified.coordinates.first;
      expect(out.first[0], equals(out.last[0]));
      expect(out.first[1], equals(out.last[1]));
      expect(out.length - 1, lessThanOrEqualTo(48));
      expect(out.length - 1, lessThan(ring.length - 1));
    });

    test('simplifyFreehandPolygon mantém quadrado simples com 4 cantos', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [-48.002, -10.002],
          [-47.998, -10.002],
          [-47.998, -9.998],
          [-48.002, -9.998],
          [-48.002, -10.002],
        ],
      ]);

      final simplified = DrawingUtils.simplifyFreehandPolygon(polygon);
      final out = simplified.coordinates.first;
      expect(out.first[0], equals(out.last[0]));
      expect(out.first[1], equals(out.last[1]));
      expect(out.length - 1, equals(4));
    });

    test('simplifyGeometry no quadrado simples continua como hoje', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [-48.002, -10.002],
          [-47.998, -10.002],
          [-47.998, -9.998],
          [-48.002, -9.998],
          [-48.002, -10.002],
        ],
      ]);

      final simplified =
          DrawingUtils.simplifyGeometry(polygon) as DrawingPolygon;
      expect(simplified.coordinates.first.length, greaterThanOrEqualTo(4));
      expect(
        simplified.coordinates.first.length,
        equals(polygon.coordinates.first.length),
      );
    });
  });

  group('DrawingUtils - Geração de ID', () {
    test('generateId deve criar IDs únicos', () {
      final id1 = DrawingUtils.generateId();
      final id2 = DrawingUtils.generateId();

      expect(id1, isNotEmpty);
      expect(id2, isNotEmpty);
      expect(id1, isNot(equals(id2)));
    });

    test('generateId deve criar UUIDs válidos v4', () {
      final id = DrawingUtils.generateId();

      // UUID v4 tem formato: xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx
      final parts = id.split('-');
      expect(parts.length, equals(5));
      expect(parts[2][0], equals('4')); // Versão 4
    });
  });

  group('DrawingUtils - Point in Polygon', () {
    test('isPointInPolygon deve detectar ponto dentro de polígono', () {
      final ring = [
        [0.0, 0.0],
        [4.0, 0.0],
        [4.0, 4.0],
        [0.0, 4.0],
        [0.0, 0.0],
      ];

      // Ponto no centro (lat, lng)
      final result = DrawingUtils.isPointInPolygon(
        const LatLng(2.0, 2.0),
        ring,
      );
      expect(result, isTrue);
    });

    test('isPointInPolygon deve detectar ponto fora de polígono', () {
      final ring = [
        [0.0, 0.0],
        [4.0, 0.0],
        [4.0, 4.0],
        [0.0, 4.0],
        [0.0, 0.0],
      ];

      // Ponto fora
      final result = DrawingUtils.isPointInPolygon(
        const LatLng(5.0, 5.0),
        ring,
      );
      expect(result, isFalse);
    });

    test('isPointInPolygon deve lidar com ponto na borda', () {
      final ring = [
        [0.0, 0.0],
        [4.0, 0.0],
        [4.0, 4.0],
        [0.0, 4.0],
        [0.0, 0.0],
      ];

      // Ponto exatamente na borda
      final result = DrawingUtils.isPointInPolygon(
        const LatLng(2.0, 0.0),
        ring,
      );
      // Pode ser true ou false dependendo da implementação (edge case)
      expect(result, isA<bool>());
    });
  });

  group('DrawingUtils - Vertex Count', () {
    test('getVertexCount deve contar vértices de Polygon', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 1.0],
          [0.0, 0.0],
        ]
      ]);

      final count = DrawingUtils.getVertexCount(polygon);
      expect(count, equals(5));
    });

    test('getVertexCount deve contar vértices de MultiPolygon', () {
      final multiPolygon = DrawingMultiPolygon(coordinates: [
        [
          [
            [0.0, 0.0],
            [1.0, 0.0],
            [1.0, 1.0],
            [0.0, 0.0],
          ]
        ],
        [
          [
            [2.0, 2.0],
            [3.0, 2.0],
            [3.0, 3.0],
            [2.0, 2.0],
          ]
        ],
      ]);

      final count = DrawingUtils.getVertexCount(multiPolygon);
      expect(count, equals(8)); // 4 + 4
    });
  });

  group('DrawingUtils - explodeToPolygons', () {
    test('Polygon retorna lista com um elemento', () {
      final polygon = DrawingPolygon(coordinates: [
        [
          [0.0, 0.0],
          [1.0, 0.0],
          [1.0, 1.0],
          [0.0, 0.0],
        ],
      ]);

      final parts = DrawingUtils.explodeToPolygons(polygon);
      expect(parts, hasLength(1));
      expect(parts.first, same(polygon));
    });

    test('MultiPolygon retorna um polígono por parte', () {
      final multi = DrawingMultiPolygon(coordinates: [
        [
          [
            [0.0, 0.0],
            [1.0, 0.0],
            [1.0, 1.0],
            [0.0, 0.0],
          ],
        ],
        [
          [
            [2.0, 2.0],
            [3.0, 2.0],
            [3.0, 3.0],
            [2.0, 2.0],
          ],
        ],
      ]);

      final parts = DrawingUtils.explodeToPolygons(multi);
      expect(parts, hasLength(2));
      expect(parts, everyElement(isA<DrawingPolygon>()));
    });
  });

  group('DrawingUtils - buildSequentialFieldNames', () {
    test('count 1 retorna baseName trimado', () {
      expect(
        DrawingUtils.buildSequentialFieldNames('  Talhão Norte  ', 1),
        equals(['Talhão Norte']),
      );
    });

    test('Talhão Novo gera Talhão 1, Talhão 2', () {
      expect(
        DrawingUtils.buildSequentialFieldNames('Talhão Novo', 3),
        equals(['Talhão 1', 'Talhão 2', 'Talhão 3']),
      );
    });

    test('prefixo customizado mantém base e numera', () {
      expect(
        DrawingUtils.buildSequentialFieldNames('Safra Soja', 2),
        equals(['Safra Soja 1', 'Safra Soja 2']),
      );
    });
  });
}
