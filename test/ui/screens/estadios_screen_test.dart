import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/domain/soy_phenology.dart';
import 'package:soloforte_app/ui/screens/estadios_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ilustracoes = {
    for (final estadio in kEstadios) ?estadioImageAssetPath(estadio.code),
  };

  test('toda ilustração existe no bundle', () async {
    expect(ilustracoes, isNotEmpty);

    for (final caminho in ilustracoes) {
      final dados = await rootBundle.load(caminho);
      expect(dados.lengthInBytes, greaterThan(0), reason: caminho);
    }
  });

  test('toda ilustração é quadrada, para o aro ficar redondo', () async {
    expect(ilustracoes, isNotEmpty);

    for (final caminho in ilustracoes) {
      final dados = await rootBundle.load(caminho);
      final imagem = await decodeImageFromList(dados.buffer.asUint8List());
      expect(
        imagem.width,
        imagem.height,
        reason: '$caminho precisa ser quadrada, com o aro na borda',
      );
      imagem.dispose();
    }
  });

  test('estadioDisplayTitle remove o código do nome', () {
    expect(estadioDisplayTitle(kEstadios.first), 'Emergência');
  });

  test('toda fase do calendário tem ilustração', () {
    for (final estadio in kEstadios) {
      expect(
        estadioImageAssetPath(estadio.code),
        isNotNull,
        reason: '${estadio.code} está sem ilustração',
      );
    }
  });

  testWidgets('VE usa a ilustração e o nome Emergência', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: EstadiosScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Emergência'), findsWidgets);
    expect(find.text('VE - Emergência'), findsNothing);

    expect(find.byKey(const Key('estadio-thumb-VE')), findsOneWidget);
    expect(find.byKey(const Key('estadio-badge-VE')), findsNothing);
  });

  testWidgets('V5 mostra a ilustração', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: EstadiosScreen()));
    await tester.pump();

    final v5Index = kEstadios.indexWhere((e) => e.code == 'V5');
    expect(v5Index, greaterThanOrEqualTo(0));

    await tester.scrollUntilVisible(
      find.text('5ª Trifoliolada'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();

    expect(find.byKey(const Key('estadio-thumb-V5')), findsOneWidget);
    expect(find.byKey(const Key('estadio-badge-V5')), findsNothing);
  });

  testWidgets('cartão mostra sigla e nome, e abre com os pontos de atenção', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: EstadiosScreen()));
    final first = kEstadios.first;

    expect(find.byKey(const Key('estadio-thumb-VE')), findsOneWidget);
    expect(find.text('Emergência'), findsOneWidget);
    expect(find.text('VE - Emergência'), findsNothing);
    expect(find.text(first.attention.first), findsNothing);

    await tester.tap(find.text('Emergência'));
    await tester.pumpAndSettle();

    expect(find.text('VE · Começa na emergência'), findsOneWidget);
    for (final note in first.attention) {
      expect(find.text(note), findsOneWidget);
    }
  });
}
