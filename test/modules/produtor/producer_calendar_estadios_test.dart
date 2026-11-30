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

  test('estadioDisplayTitle remove o código do nome', () {
    expect(estadioDisplayTitle(kEstadios.first), 'Emergência');
  });

  test('estadioImageAssetPath cobre VE e V5', () {
    expect(estadioImageAssetPath('VE'), 'assets/ESTADIOS/VE.png');
    expect(estadioImageAssetPath('V5'), isNull);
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

  testWidgets('V5 mostra selo de texto sem arte', (tester) async {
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

    expect(find.byKey(const Key('estadio-badge-V5')), findsOneWidget);
    expect(find.byKey(const Key('estadio-thumb-V5')), findsNothing);
  });
}