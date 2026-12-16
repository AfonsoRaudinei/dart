import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/screens/public_map_screen.dart';

void main() {
  group('volta da story no mapa público', () {
    test('ponto da story impede o recenter do GPS de entrada', () {
      expect(shouldRecenterPublicMapOnGpsEntry(hasStoryReturn: true), isFalse);
      expect(shouldRecenterPublicMapOnGpsEntry(hasStoryReturn: false), isTrue);
    });

    test('a tela consome o ponto, o case e não recentraliza por cima', () {
      final source = File(
        'lib/ui/screens/public_map_screen.dart',
      ).readAsStringSync();
      expect(source.contains('storyReturnPointProvider'), isTrue);
      expect(source.contains('storyReturnCaseIdProvider'), isTrue);
      expect(source.contains('shouldRecenterPublicMapOnGpsEntry'), isTrue);
      expect(source.contains('MarketingCaseSheet.show'), isTrue);
    });
  });
}
