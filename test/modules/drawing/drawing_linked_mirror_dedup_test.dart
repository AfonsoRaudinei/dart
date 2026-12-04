import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';

void main() {
  group('drawingLinkedSourceId', () {
    test('tira o prefixo vinc_ inclusive em parte de MultiPolygon', () {
      expect(drawingLinkedSourceId('vinc_a__parte_2'), 'a__parte_2');
    });
  });

  group('shouldKeepLinkedMirrorOnMap', () {
    test('false quando o original já está no mapa do dono', () {
      expect(
        shouldKeepLinkedMirrorOnMap(
          mirrorId: 'vinc_draw-1',
          ownerIds: {'draw-1'},
        ),
        isFalse,
      );
    });

    test('true quando o original não está no aparelho', () {
      expect(
        shouldKeepLinkedMirrorOnMap(
          mirrorId: 'vinc_draw-1',
          ownerIds: {'draw-2'},
        ),
        isTrue,
      );
    });

    test('false quando a própria cópia vinc_ já está na lista', () {
      expect(
        shouldKeepLinkedMirrorOnMap(
          mirrorId: 'vinc_draw-1',
          ownerIds: {'vinc_draw-1'},
        ),
        isFalse,
      );
    });
  });
}
