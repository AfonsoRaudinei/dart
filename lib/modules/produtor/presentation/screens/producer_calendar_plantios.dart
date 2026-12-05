import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../../core/contracts/i_soy_manejo_confirmations_provider.dart';
import '../../../../core/domain/soy_manejo_confirmation.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../plantios/producer_planting_card.dart';
import '../plantios/producer_plantios_activities.dart';
import '../plantios/producer_plantios_legend.dart';
import '../plantios/producer_plantios_month_calendar.dart';
import '../plantios/producer_plantios_params_sheet.dart';
import '../plantios/producer_plantios_providers.dart';
import '../plantios/producer_plantios_schedule_sheet.dart';
import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/components/premium/premium_segmented_bar.dart';

class ProducerCalendarPlantios extends ConsumerStatefulWidget {
  const ProducerCalendarPlantios({super.key});

  @override
  ConsumerState<ProducerCalendarPlantios> createState() =>
      _ProducerCalendarPlantiosState();
}

class _ProducerCalendarPlantiosState
    extends ConsumerState<ProducerCalendarPlantios> {
  DateTime _calendarMonth = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final plantings = ref.watch(producerCropPlantingsProvider);
    return plantings.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Não deu para carregar os plantios. '
            'Saia desta tela e abra de novo.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
      data: (entries) => _PlantiosBody(
        entries: entries,
        calendarMonth: _calendarMonth,
        onMonthChanged: (month) => setState(() => _calendarMonth = month),
      ),
    );
  }
}

class _PlantiosBody extends ConsumerWidget {
  const _PlantiosBody({
    required this.entries,
    required this.calendarMonth,
    required this.onMonthChanged,
  });

  final List<ProducerCropPlanting> entries;
  final DateTime calendarMonth;
  final ValueChanged<DateTime> onMonthChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Você ainda não tem talhão no mapa. '
            'Desenhe um ou vincule sua propriedade.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final chosenFarm = ref.watch(plantiosFarmFilterProvider);
    final chosenCultivar = ref.watch(plantiosCultivarFilterProvider);
    final viewMode = ref.watch(plantiosViewModeProvider);

    // Talhão vindo do vínculo guarda só o id da fazenda no aparelho.
    final named = _withFarmNames(
      entries,
      ref.watch(plantiosLinkedFarmNamesProvider).value ?? const {},
    );

    final farms = _farmOptions(named);
    // Escolha que sumiu da lista volta para "Todas".
    final farmFilter = farms.any((f) => f.id == chosenFarm) ? chosenFarm : null;
    final cultivars = _cultivarOptions(named, farmFilter);
    final cultivarFilter = cultivars.contains(chosenCultivar)
        ? chosenCultivar
        : null;
    final filtered = _filtered(named, farmFilter, cultivarFilter);
    final paramsByFarm = _paramsByFarm(ref, filtered);
    final selectedFarmName = farmFilter == null
        ? null
        : farms.where((f) => f.id == farmFilter).map((f) => f.name).firstOrNull;

    final book =
        ref.watch(soyManejoConfirmationBookProvider).value ??
        SoyManejoConfirmationBook.empty();
    final actions = <ProducerPlannedAction>[];
    final today = DateTime.now();

    for (final planting in filtered) {
      if (!culturaUsaManejoSoja(planting.cultura)) continue;
      final params = _paramsForPlanting(paramsByFarm, planting);
      final cronograma = calcularCronogramaSoja(
        dataPlantioIso: planting.dataPlantio,
        cicloDias: planting.cicloDias,
        params: params,
      );
      if (cronograma == null) continue;
      final cycleKey = soyManejoCycleKey(
        safra: planting.safra,
        dataPlantioIso: planting.dataPlantio,
      );
      for (final stage in cronograma.stages) {
        actions.add(
          ProducerPlannedAction(
            fieldName: planting.fieldName,
            farmName: planting.farmName.trim(),
            stage: stage,
            status: soyManejoStatus(
              latest: book.latest(
                drawingId: planting.fieldId,
                cycleKey: cycleKey,
                stage: stage.kind,
              ),
              stageDate: stage.date,
              today: today,
            ),
            onTap: () => showProducerPlantiosScheduleSheet(
              context: context,
              planting: planting,
              cronograma: cronograma,
            ),
          ),
        );
      }
    }

    return ListView(
      key: const Key('producer-calendar-plantios'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, kFabSafeArea),
      children: [
        _FiltersRow(
          farms: farms,
          cultivars: cultivars,
          farmId: farmFilter,
          cultivar: cultivarFilter,
          onFarmChanged: (id) {
            ref.read(plantiosFarmFilterProvider.notifier).state = id;
            ref.read(plantiosCultivarFilterProvider.notifier).state = null;
          },
          onCultivarChanged: (value) {
            ref.read(plantiosCultivarFilterProvider.notifier).state = value;
          },
        ),
        if (farmFilter != null &&
            farmFilter.isNotEmpty &&
            selectedFarmName != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const Key('producer-plantios-params-button'),
              onPressed: () => showProducerPlantiosParamsSheet(
                context: context,
                ref: ref,
                farmId: farmFilter,
                farmName: selectedFarmName,
              ),
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('Parâmetros'),
            ),
          ),
        ],
        const SizedBox(height: 4),
        _ViewToggle(),
        const SizedBox(height: 12),
        ProducerPlantiosActivities(actions: actions),
        if (viewMode == PlantiosViewMode.calendario)
          Container(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            decoration: premiumCardDecoration(context),
            child: ProducerPlantiosMonthCalendar(
              month: calendarMonth,
              dayColors: soyManejoCalendarDayColors(
                actions.map((a) => (date: a.stage.date, status: a.status)),
                today: today,
              ),
              onPreviousMonth: () => onMonthChanged(
                DateTime(calendarMonth.year, calendarMonth.month - 1),
              ),
              onNextMonth: () => onMonthChanged(
                DateTime(calendarMonth.year, calendarMonth.month + 1),
              ),
            ),
          )
        else
          ...filtered.map(
            (planting) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ProducerPlantingCard(
                planting: planting,
                params: _paramsForPlanting(paramsByFarm, planting),
              ),
            ),
          ),
        const SizedBox(height: 16),
        const ProducerPlantiosLegend(),
      ],
    );
  }
}

List<ProducerCropPlanting> _withFarmNames(
  List<ProducerCropPlanting> entries,
  Map<String, String> linkedNames,
) {
  return entries
      .map((entry) {
        if (entry.farmName.trim().isNotEmpty) return entry;
        final name = linkedNames[entry.farmId?.trim() ?? ''];
        if (name == null) return entry;
        return entry.withFarmName(name);
      })
      .toList(growable: false);
}

Map<String, SoyManejoParams> _paramsByFarm(
  WidgetRef ref,
  List<ProducerCropPlanting> plantings,
) {
  final farmIds = plantings
      .map((p) => p.farmId?.trim() ?? '')
      .where((id) => id.isNotEmpty)
      .toSet();
  final map = <String, SoyManejoParams>{};
  for (final id in farmIds) {
    map[id] =
        ref.watch(farmSoyManejoParamsProvider(id)).value ??
        SoyManejoParams.defaults;
  }
  return map;
}

SoyManejoParams _paramsForPlanting(
  Map<String, SoyManejoParams> byFarm,
  ProducerCropPlanting planting,
) {
  final id = planting.farmId?.trim() ?? '';
  if (id.isEmpty) return SoyManejoParams.defaults;
  return byFarm[id] ?? SoyManejoParams.defaults;
}

class _FarmOption {
  const _FarmOption({required this.id, required this.name});
  final String id;
  final String name;
}

List<_FarmOption> _farmOptions(List<ProducerCropPlanting> entries) {
  final map = <String, String>{};
  for (final entry in entries) {
    final id = entry.farmId?.trim() ?? '';
    if (id.isEmpty) continue;
    final name = entry.farmName.trim();
    map[id] = name.isEmpty ? 'Fazenda' : name;
  }
  final list = map.entries
      .map((e) => _FarmOption(id: e.key, name: e.value))
      .toList(growable: false);
  list.sort((a, b) => a.name.compareTo(b.name));
  return list;
}

List<String> _cultivarOptions(
  List<ProducerCropPlanting> entries,
  String? farmId,
) {
  final set = <String>{};
  for (final entry in entries) {
    if (farmId != null && entry.farmId != farmId) continue;
    final material = entry.material?.trim() ?? '';
    if (material.isNotEmpty) set.add(material);
  }
  final list = set.toList(growable: false)..sort();
  return list;
}

List<ProducerCropPlanting> _filtered(
  List<ProducerCropPlanting> entries,
  String? farmId,
  String? cultivar,
) {
  return entries
      .where((entry) {
        if (farmId != null && entry.farmId != farmId) return false;
        if (cultivar != null && (entry.material?.trim() ?? '') != cultivar) {
          return false;
        }
        return true;
      })
      .toList(growable: false);
}

class _FiltersRow extends StatelessWidget {
  const _FiltersRow({
    required this.farms,
    required this.cultivars,
    required this.farmId,
    required this.cultivar,
    required this.onFarmChanged,
    required this.onCultivarChanged,
  });

  final List<_FarmOption> farms;
  final List<String> cultivars;
  final String? farmId;
  final String? cultivar;
  final ValueChanged<String?> onFarmChanged;
  final ValueChanged<String?> onCultivarChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String?>(
            key: const Key('producer-plantios-farm-filter'),
            isExpanded: true,
            initialValue: farmId,
            decoration: const InputDecoration(labelText: 'Fazenda'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Todas')),
              ...farms.map(
                (farm) =>
                    DropdownMenuItem(value: farm.id, child: Text(farm.name)),
              ),
            ],
            onChanged: onFarmChanged,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<String?>(
            key: const Key('producer-plantios-cultivar-filter'),
            isExpanded: true,
            initialValue: cultivar,
            decoration: const InputDecoration(labelText: 'Cultivar'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Todas')),
              ...cultivars.map(
                (c) => DropdownMenuItem(value: c, child: Text(c)),
              ),
            ],
            onChanged: onCultivarChanged,
          ),
        ),
      ],
    );
  }
}

class _ViewToggle extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(plantiosViewModeProvider);
    return PremiumSegmentedBar<PlantiosViewMode>(
      key: const Key('producer-plantios-view-toggle'),
      segments: const [
        (value: PlantiosViewMode.lista, label: 'Lista'),
        (value: PlantiosViewMode.calendario, label: 'Calendário'),
      ],
      selected: mode,
      onChanged: (next) {
        ref.read(plantiosViewModeProvider.notifier).state = next;
      },
    );
  }
}
