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
  (FeedbackType, FeedbackModule, FeedbackImpact, String)? sent;

  @override
  Future<FeedbackStats> getStats() async => FeedbackStats.empty();

  @override
  Future<void> sendFeedback({
    required FeedbackType type,
    required FeedbackModule module,
    required FeedbackImpact impact,
    required String message,
  }) async {
    sent = (type, module, impact, message);
  }
}

Future<_FakeRepository> _pumpScreen(
  WidgetTester tester, {
  Size size = const Size(400, 900),
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  final repository = _FakeRepository();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [feedbackRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
        home: const FeedbackScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pumpAndSettle();
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _answerUntilMessage(
  WidgetTester tester, {
  String impact = 'Alto',
}) async {
  await _tap(tester, 'Algo deu errado');
  await _tap(tester, 'Mapa');
  await _tap(tester, impact);
}

void main() {
  test('Clima não é selecionável, mas registros antigos são lidos', () {
    expect(FeedbackModule.selectable, isNot(contains(FeedbackModule.weather)));
    expect(FeedbackModule.fromStorageValue('weather'), FeedbackModule.weather);
  });

  testWidgets('mostra uma pergunta por vez e não oferece Clima', (
    tester,
  ) async {
    await _pumpScreen(tester);
    expect(find.text('Passo 1 de 4'), findsOneWidget);
    expect(find.text('Seus feedbacks'), findsOneWidget);
    expect(find.byType(ElevatedButton), findsNothing);

    await _tap(tester, 'Algo deu errado');

    expect(find.text('Passo 2 de 4'), findsOneWidget);
    expect(find.text('Seus feedbacks'), findsNothing);
    expect(find.text('Mapa'), findsOneWidget);
    expect(find.text('Clima'), findsNothing);
  });

  testWidgets('envia as respostas escolhidas e mostra o agradecimento', (
    tester,
  ) async {
    final repository = await _pumpScreen(tester);
    await _answerUntilMessage(tester);
    await tester.enterText(find.byType(TextFormField), 'O mapa não carregou');
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(repository.sent, (
      FeedbackType.bug,
      FeedbackModule.map,
      FeedbackImpact.high,
      'O mapa não carregou',
    ));
    expect(find.text('Obrigado!'), findsOneWidget);

    await _tap(tester, 'Enviar outro feedback');
    expect(find.text('Passo 1 de 4'), findsOneWidget);
  });

  testWidgets('alterar uma resposta preserva as demais e a mensagem', (
    tester,
  ) async {
    await _pumpScreen(tester);
    await _answerUntilMessage(tester);
    await tester.enterText(find.byType(TextFormField), 'texto já escrito');

    await _tap(tester, 'Mapa');
    expect(find.text('Passo 2 de 4'), findsOneWidget);
    await _tap(tester, 'Agenda');

    expect(find.text('Passo 4 de 4'), findsOneWidget);
    expect(find.text('Agenda'), findsOneWidget);
    expect(find.text('Alto'), findsOneWidget);
    expect(find.text('texto já escrito'), findsOneWidget);
  });

  testWidgets('elogio não aceita impacto crítico já escolhido', (tester) async {
    await _pumpScreen(tester);
    await _answerUntilMessage(tester, impact: 'Crítico');
    await _tap(tester, 'Problema');
    await _tap(tester, 'Quero elogiar');

    expect(find.text('Passo 3 de 4'), findsOneWidget);
    expect(find.text('Crítico'), findsNothing);
  });

  testWidgets('erro da mensagem some assim que é corrigida', (tester) async {
    await _pumpScreen(tester);
    await _answerUntilMessage(tester);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
    expect(find.text('Por favor, escreva sua mensagem'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField),
      'mensagem longa o suficiente',
    );
    await tester.pumpAndSettle();
    expect(find.text('Por favor, escreva sua mensagem'), findsNothing);
  });

  testWidgets('tela pequena, texto grande e sem animação não estouram', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      size: const Size(360, 640),
      textScale: 1.5,
      reduceMotion: true,
    );
    await _answerUntilMessage(tester);
    expect(find.text('Passo 4 de 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
