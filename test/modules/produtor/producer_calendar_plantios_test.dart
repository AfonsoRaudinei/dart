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
    expect(find.text('Adicionar'), findsNWidgets(3));
    expect(find.text(todayLabel), findsWidgets);
    expect(
      find.byKey(const Key('producer-plantios-view-toggle')),
      findsOneWidget,
    );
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

  testWidgets('toque grava a cultivar', (tester) async {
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
          canEdit: false,
          cultivarEditable: true,
        ),
      ],
    );

    await tester.tap(find.byKey(const Key('producer-planting-cultivar-empty')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('producer-planting-cultivar-input')),
      'TMG 2381',
    );
    await tester.tap(find.byKey(const Key('producer-planting-cultivar-ok')));
    await tester.pumpAndSettle();

    expect(calendar.material, 'TMG 2381');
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
    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('talhão do vínculo mostra a fazenda no cartão e na agenda', (
    tester,
  ) async {
    await _pump(
      tester,
      calendar: _FakeCalendar(),
      linkedFarmNames: const {'farm-1': 'Fazenda do Vínculo'},
      plantings: [
        ProducerCropPlanting(
          fieldId: 'linked',
          fieldName: 'Talhão 1',
          farmId: 'farm-1',
          farmName: '',
          material: null,
          cultura: 'Soja',
          safra: null,
          dataPlantio: todayIso,
          dataEmergencia: null,
          cicloDias: 120,
          canEdit: false,
        ),
      ],
    );

    // A ação de hoje já aparece no cartão aberto de pendências.
    expect(find.text('Emergência · Fazenda do Vínculo'), findsNothing);
    expect(find.textContaining('· Fazenda do Vínculo'), findsNothing);
    await tester.tap(
      find.byKey(const Key('producer-plantios-section-proximas')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('· Fazenda do Vínculo'), findsWidgets);
    expect(find.text('Fazenda do Vínculo · Soja'), findsOneWidget);
  });

  testWidgets('seções abrem e fecham, com a contagem sempre à vista', (
    tester,
  ) async {
    final started = DateTime(today.year, today.month, today.day - 6);
    await _pump(
      tester,
      calendar: _FakeCalendar(),
      plantings: [
        ProducerCropPlanting(
          fieldId: 'soy',
          fieldName: 'Talhão A',
          farmId: 'farm-1',
          farmName: 'Fazenda Norte',
          material: null,
          cultura: 'Soja',
          safra: null,
          dataPlantio: _iso(started),
          dataEmergencia: null,
          cicloDias: 120,
          canEdit: true,
        ),
      ],
    );
    const waiting = Key('producer-plantios-section-aguardando');
    const upcoming = Key('producer-plantios-section-proximas');

    // Começo: pendências abertas, próximas e legenda fechadas.
    expect(find.text('Emergência · Fazenda Norte'), findsOneWidget);
    expect(find.text('Pós-emergente · Fazenda Norte'), findsNothing);
    expect(find.text('Não feita'), findsNothing);
    expect(
      find.descendant(of: find.byKey(upcoming), matching: find.text('7')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(waiting));
    await tester.tap(find.byKey(upcoming));
    await tester.tap(
      find.byKey(const Key('producer-plantios-section-legenda')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Emergência · Fazenda Norte'), findsNothing);
    expect(find.text('Pós-emergente · Fazenda Norte'), findsOneWidget);
    expect(find.text('Não feita'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(waiting), matching: find.text('1')),
      findsOneWidget,
    );
  });

  testWidgets('talhão sem datas diz o próximo passo conforme o dono', (
    tester,
  ) async {
    ProducerCropPlanting pending(String id, {required bool canEdit}) {
      return ProducerCropPlanting(
        fieldId: id,
        fieldName: id,
        farmId: null,
        farmName: '',
        material: null,
        cultura: null,
        safra: null,
        dataPlantio: null,
        dataEmergencia: null,
        cicloDias: null,
        canEdit: canEdit,
      );
    }

    await _pump(
      tester,
      calendar: _FakeCalendar(),
      plantings: [
        pending('proprio', canEdit: true),
        pending('consultor', canEdit: false),
      ],
    );

    expect(
      find.text('Preencha o plantio e o ciclo para ver as datas deste talhão.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Este talhão ainda está sem plantio ou ciclo. Fale com seu consultor.',
      ),
      findsOneWidget,
    );
  });
}

Future<void> _pump(
  WidgetTester tester, {
  required List<ProducerCropPlanting> plantings,
  required _FakeCalendar calendar,
  Map<String, String> linkedFarmNames = const {},
}) async {
  // Tela alta: a lista é preguiçosa e os testes procuram todos os cartões.
  tester.view.physicalSize = const Size(1200, 3600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        producerCropPlantingsProvider.overrideWith((ref) async => plantings),
        producerCropCalendarProvider.overrideWithValue(calendar),
        plantiosLinkedFarmNamesProvider.overrideWith(
          (ref) async => linkedFarmNames,
        ),
        farmSoyManejoParamsProvider(
          'farm-1',
        ).overrideWith((ref) async => SoyManejoParams.defaults),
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
  String? material;
  int saves = 0;

  @override
  Future<List<ProducerCropPlanting>> listForProducer() async => const [];

  @override
  Future<void> savePlanting({
    required String fieldId,
    String? dataPlantio,
    String? dataEmergencia,
    String? cicloDias,
    String? material,
  }) async {
    this.material = material;
    saves += 1;
    this.fieldId = fieldId;
    this.dataPlantio = dataPlantio;
    this.dataEmergencia = dataEmergencia;
    this.cicloDias = cicloDias;
  }
}
