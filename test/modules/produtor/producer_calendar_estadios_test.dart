import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/domain/soy_phenology.dart';
import 'package:soloforte_app/modules/produtor/presentation/screens/producer_calendar_estadios.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundle inclui VE.png', () async {
    final data = await rootBundle.load('assets/ESTADIOS/VE.png');
    expect(data.lengthInBytes, greaterThan(0));
  });

  test('toda ilustração é quadrada, para o aro ficar redondo', () async {
    final caminhos = {
      for (final estadio in kEstadios) ?estadioImageAssetPath(estadio.code),
    };
    expect(caminhos, isNotEmpty);

    for (final caminho in caminhos) {
      // Largura e altura no cabeçalho do PNG.
      final dados = await rootBundle.load(caminho);
      expect(
        dados.getUint32(16),
        dados.getUint32(20),
        reason: '$caminho precisa ser quadrada, com o aro na borda',
      );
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
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProducerCalendarEstadios())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Emergência'), findsWidgets);
    expect(find.text('VE - Emergência'), findsNothing);

    expect(find.byKey(const Key('estadio-thumb-VE')), findsOneWidget);
    expect(find.byKey(const Key('estadio-badge-VE')), findsNothing);
  });

  testWidgets('V5 mostra a ilustração', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProducerCalendarEstadios())),
    );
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
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ProducerCalendarEstadios())),
    );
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
