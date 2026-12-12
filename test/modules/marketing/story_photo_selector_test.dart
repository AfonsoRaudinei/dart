import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/presentation/widgets/story_photo_selector.dart';

void main() {
  testWidgets('mostra uma miniatura por foto e devolve a escolhida', (
    tester,
  ) async {
    int? escolhida;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StoryPhotoSelector(
            urls: const [
              'https://example.com/a.jpg',
              'https://example.com/b.jpg',
              'https://example.com/c.jpg',
            ],
            selected: 0,
            onSelected: (i) => escolhida = i,
          ),
        ),
      ),
    );

    for (var i = 0; i < 3; i++) {
      expect(find.byKey(ValueKey('story-foto-$i')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('story-foto-2')));
    expect(escolhida, 2);
  });
}
