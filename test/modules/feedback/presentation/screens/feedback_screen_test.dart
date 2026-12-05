import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/feedback/domain/entities/feedback_impact.dart';
import 'package:soloforte_app/modules/feedback/domain/entities/feedback_module.dart';
import 'package:soloforte_app/modules/feedback/domain/entities/feedback_stats.dart';
import 'package:soloforte_app/modules/feedback/domain/entities/feedback_type.dart';
import 'package:soloforte_app/modules/feedback/domain/repositories/i_feedback_repository.dart';
import 'package:soloforte_app/modules/feedback/presentation/controllers/feedback_controller.dart';
import 'package:soloforte_app/modules/feedback/presentation/screens/feedback_screen.dart';

class _FakeRepository implements IFeedbackRepository {
  @override
  Future<FeedbackStats> getStats() async => FeedbackStats.empty();

  @override
  Future<void> sendFeedback({
    required FeedbackType type,
    required FeedbackModule module,
    required FeedbackImpact impact,
    required String message,
  }) async {}
}

Future<void> _pumpScreen(WidgetTester tester) async {
  // Largura folgada: a fonte de teste é mais larga que a do aparelho.
  tester.view.physicalSize = const Size(700, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        feedbackRepositoryProvider.overrideWithValue(_FakeRepository()),
      ],
      child: const MaterialApp(home: FeedbackScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Clima não é selecionável, mas registros antigos são lidos', () {
    expect(FeedbackModule.selectable, isNot(contains(FeedbackModule.weather)));
    expect(FeedbackModule.fromStorageValue('weather'), FeedbackModule.weather);
  });

  testWidgets('dropdown de módulo não oferece Clima', (tester) async {
    await _pumpScreen(tester);

    await tester.tap(find.byType(DropdownButtonFormField<FeedbackModule>));
    await tester.pumpAndSettle();

    expect(find.text('Mapa'), findsWidgets);
    expect(find.text('Clima'), findsNothing);
  });

  testWidgets('erros somem assim que o campo é corrigido', (tester) async {
    await _pumpScreen(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(find.text('Selecione o tipo de feedback'), findsOneWidget);
    expect(find.text('Por favor, escreva sua mensagem'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bug_report_outlined).first);
    await tester.enterText(
      find.byType(TextFormField),
      'mensagem longa o suficiente',
    );
    await tester.pumpAndSettle();

    expect(find.text('Selecione o tipo de feedback'), findsNothing);
    expect(find.text('Por favor, escreva sua mensagem'), findsNothing);
  });
}
