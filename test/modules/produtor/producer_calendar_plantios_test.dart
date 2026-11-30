import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:soloforte_app/core/contracts/i_producer_crop_calendar.dart';
import 'package:soloforte_app/core/contracts/i_producer_crop_calendar_provider.dart';
import 'package:soloforte_app/core/domain/soy_manejo_schedule.dart';
import 'package:soloforte_app/modules/produtor/presentation/plantios/producer_plantios_providers.dart';
import 'package:soloforte_app/modules/produtor/presentation/screens/producer_calendar_plantios.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime.now();
  final day = DateTime(today.year, today.month, today.day);
  final todayIso = _iso(day);
  final todayLabel = DateFormat('dd/MM/yyyy').format(day);

  testWidgets('lista plantio, ciclo e emergência calculada', (tester) async {
    final cronograma = calcularCronogramaSoja(
      dataPlantioIso: todayIso,
      cicloDias: 100,
    );

    await _pump(
      tester,
      calendar: _FakeCalendar(),
      plantings: [
        ProducerCropPlanting(
          fieldId: 'soy',
          fieldName: 'Talhão A',
          farmId: 'farm-1',
          farmName: 'Fazenda Norte',
          material: 'TMG',
          cultura: 'Soja',
          safra: '2026/2027',
          dataPlantio: todayIso,
          dataEmergencia: null,
          cicloDias: 120,
          canEdit: true,
        ),
        const ProducerCropPlanting(
          fieldId: 'empty',
          fieldName: 'Talhão B',
          farmId: null,
          farmName: '',
          material: null,
          cultura: null,
          safra: null,
          dataPlantio: null,
          dataEmergencia: null,
          cicloDias: null,
          canEdit: true,
        ),
      ],
    );

    expect(find.text('Talhão A'), findsOneWidget);
    expect(find.textContaining('Fazenda Norte'), findsWidgets);
    expect(find.text('120 dias'), findsOneWidget);
    expect(find.text('Emergência (calc.)'), findsOneWidget);
    expect(
      find.text(DateFormat('dd/MM/yyyy').format(cronograma!.emergencia)),
      findsOneWidget,
    );
    expect(find.text('Talhão B'), findsOneWidget);
    expect(find.text('Adicionar'), findsNWidgets(2));
    expect(find.text(todayLabel), findsWidgets);
    expect(find.byKey(const Key('producer-plantios-view-toggle')), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('toque grava só a data de plantio', (tester) async {
    final calendar = _FakeCalendar();
    await _pump(
      tester,
      calendar: calendar,
      plantings: const [
        ProducerCropPlanting(
          fieldId: 'empty',
          fieldName: 'Talhão B',
          farmId: null,
          farmName: '',
          material: null,
          cultura: null,
          safra: null,
          dataPlantio: null,
          dataEmergencia: null,
          cicloDias: null,
          canEdit: true,
        ),
      ],
    );

    await tester.tap(find.byKey(const Key('producer-planting-plantio-empty')));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    await tester.tap(find.text('10').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final picked = DateTime(day.year, day.month, 10);
    expect(calendar.saves, 1);
    expect(calendar.fieldId, 'empty');
    expect(calendar.dataPlantio, _iso(picked));
    expect(calendar.dataEmergencia, isNull);
    expect(calendar.cicloDias, isNull);
  });

  testWidgets('toque grava só o ciclo', (tester) async {
    final calendar = _FakeCalendar();
    await _pump(
      tester,
      calendar: calendar,
      plantings: const [
        ProducerCropPlanting(
          fieldId: 'empty',
          fieldName: 'Talhão B',
          farmId: null,
          farmName: '',
          material: null,
          cultura: null,
          safra: null,
          dataPlantio: null,
          dataEmergencia: null,
          cicloDias: null,
          canEdit: true,
        ),
      ],
    );

    await tester.tap(find.byKey(const Key('producer-planting-ciclo-empty')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('producer-planting-ciclo-input')),
      '118',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(calendar.saves, 1);
    expect(calendar.cicloDias, '118');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('sem edição o toque não abre o seletor', (tester) async {
    final calendar = _FakeCalendar();
    await _pump(
      tester,
      calendar: calendar,
      plantings: const [
        ProducerCropPlanting(
          fieldId: 'locked',
          fieldName: 'Talhão D',
          farmId: null,
          farmName: '',
          material: null,
          cultura: null,
          safra: null,
          dataPlantio: null,
          dataEmergencia: null,
          cicloDias: null,
          canEdit: false,
        ),
      ],
    );

    await tester.tap(find.byKey(const Key('producer-planting-plantio-locked')));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsNothing);
    expect(calendar.saves, 0);
    expect(find.text('—'), findsNWidgets(2));
  });
}

Future<void> _pump(
  WidgetTester tester, {
  required List<ProducerCropPlanting> plantings,
  required _FakeCalendar calendar,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        producerCropPlantingsProvider.overrideWith((ref) async => plantings),
        producerCropCalendarProvider.overrideWithValue(calendar),
        farmSoyManejoParamsProvider('farm-1').overrideWith(
          (ref) async => SoyManejoParams.defaults,
        ),
      ],
      child: const MaterialApp(
        locale: Locale('pt', 'BR'),
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: [Locale('pt', 'BR')],
        home: Scaffold(body: ProducerCalendarPlantios()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _iso(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

class _FakeCalendar implements IProducerCropCalendar {
  String? fieldId;
  String? dataPlantio;
  String? dataEmergencia;
  String? cicloDias;
  int saves = 0;

  @override
  Future<List<ProducerCropPlanting>> listForProducer() async => const [];

  @override
  Future<void> saveOwnPlanting({
    required String fieldId,
    String? dataPlantio,
    String? dataEmergencia,
    String? cicloDias,
  }) async {
    saves += 1;
    this.fieldId = fieldId;
    this.dataPlantio = dataPlantio;
    this.dataEmergencia = dataEmergencia;
    this.cicloDias = cicloDias;
  }
}