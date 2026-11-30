import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../../core/contracts/i_producer_crop_calendar_provider.dart';
import '../../../../core/contracts/i_soy_manejo_confirmations_provider.dart';
import '../../../../core/domain/soy_manejo_confirmation.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/domain/soy_phenology.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../plantios/producer_plantios_activities.dart';
import '../plantios/producer_plantios_legend.dart';
import '../plantios/producer_plantios_month_calendar.dart';
import '../plantios/producer_plantios_params_sheet.dart';
import '../plantios/producer_plantios_providers.dart';
import '../plantios/producer_plantios_schedule_sheet.dart';
import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/components/premium/premium_segmented_bar.dart';

final producerCropPlantingsProvider =
    FutureProvider.autoDispose<List<ProducerCropPlanting>>((ref) {
      return ref.read(producerCropCalendarProvider).listForProducer();
    });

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

    final farmFilter = ref.watch(plantiosFarmFilterProvider);
    final cultivarFilter = ref.watch(plantiosCultivarFilterProvider);
    final viewMode = ref.watch(plantiosViewModeProvider);

    // Talhão vindo do vínculo guarda só o id da fazenda no aparelho.
    final named = _withFarmNames(
      entries,
      ref.watch(plantiosLinkedFarmNamesProvider).value ?? const {},
    );

    final farms = _farmOptions(named);
    final cultivars = _cultivarOptions(named, farmFilter);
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
              child: _PlantingCard(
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
        return ProducerCropPlanting(
          fieldId: entry.fieldId,
          fieldName: entry.fieldName,
          farmId: entry.farmId,
          farmName: name,
          material: entry.material,
          cultura: entry.cultura,
          safra: entry.safra,
          dataPlantio: entry.dataPlantio,
          dataEmergencia: entry.dataEmergencia,
          cicloDias: entry.cicloDias,
          canEdit: entry.canEdit,
        );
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

class _PlantingCard extends ConsumerStatefulWidget {
  const _PlantingCard({required this.planting, required this.params});

  final ProducerCropPlanting planting;
  final SoyManejoParams params;

  @override
  ConsumerState<_PlantingCard> createState() => _PlantingCardState();
}

class _PlantingCardState extends ConsumerState<_PlantingCard> {
  bool _busy = false;

  ProducerCropPlanting get planting => widget.planting;

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');
    final subtitle = _subtitle(planting);
    final plantio = _calendarDate(planting.dataPlantio);
    final cronograma = culturaUsaManejoSoja(planting.cultura)
        ? calcularCronogramaSoja(
            dataPlantioIso: planting.dataPlantio,
            cicloDias: planting.cicloDias,
            params: widget.params,
          )
        : null;

    return DecoratedBox(
      key: ValueKey(planting.fieldId),
      decoration: premiumCardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showProducerPlantiosScheduleSheet(
            context: context,
            planting: planting,
            cronograma: cronograma,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  planting.fieldName,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.4,
                    color: context.premiumTextPrimary,
                    height: 1.2,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.premiumTextSecondary,
                      height: 1.3,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                _PlantingLine(
                  fieldKey: Key(
                    'producer-planting-plantio-${planting.fieldId}',
                  ),
                  label: 'Plantio',
                  value: plantio == null
                      ? _emptyValue(planting.canEdit)
                      : dateFormat.format(plantio),
                  filled: plantio != null,
                  enabled: planting.canEdit && !_busy,
                  onTap: _editPlantio,
                ),
                const _InsetHairline(),
                if (cronograma != null) ...[
                  _PlantingLine(
                    fieldKey: Key(
                      'producer-planting-emergencia-calc-${planting.fieldId}',
                    ),
                    label: 'Emergência (calc.)',
                    value: dateFormat.format(cronograma.emergencia),
                    filled: true,
                    enabled: false,
                    onTap: () {},
                  ),
                  const _InsetHairline(),
                ],
                _PlantingLine(
                  fieldKey: Key('producer-planting-ciclo-${planting.fieldId}'),
                  label: 'Ciclo',
                  value: planting.cicloDias == null
                      ? _emptyValue(planting.canEdit)
                      : '${planting.cicloDias} dias',
                  filled: planting.cicloDias != null,
                  enabled: planting.canEdit && !_busy,
                  onTap: _editCiclo,
                ),
                const SizedBox(height: 10),
                Text(
                  _footer(planting, dateFormat, cronograma),
                  style: TextStyle(
                    fontSize: 13,
                    color: context.premiumTextSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editPlantio() async {
    if (!planting.canEdit || _busy) return;
    _busy = true;
    unawaited(HapticFeedback.selectionClick());
    try {
      final current = _calendarDate(planting.dataPlantio);
      final picked = await showDatePicker(
        context: context,
        initialDate: current ?? DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (!mounted || picked == null) return;
      await _save(dataPlantio: _isoDate(picked));
    } finally {
      _release();
    }
  }

  Future<void> _editCiclo() async {
    if (!planting.canEdit || _busy) return;
    _busy = true;
    unawaited(HapticFeedback.selectionClick());
    try {
      final days = await showDialog<int>(
        context: context,
        builder: (context) => _CicloDialog(initial: planting.cicloDias),
      );
      if (!mounted || days == null) return;
      await _save(cicloDias: '$days');
    } finally {
      _release();
    }
  }

  Future<void> _save({String? dataPlantio, String? cicloDias}) async {
    try {
      await ref
          .read(producerCropCalendarProvider)
          .saveOwnPlanting(
            fieldId: planting.fieldId,
            dataPlantio: dataPlantio,
            cicloDias: cicloDias,
          );
      if (!mounted) return;
      ref.invalidate(producerCropPlantingsProvider);
    } catch (error) {
      if (!mounted) return;
      final message = error is StateError
          ? error.message
          : 'Não foi possível salvar o plantio.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _release() {
    if (!mounted) {
      _busy = false;
      return;
    }
    setState(() => _busy = false);
  }
}

class _PlantingLine extends StatelessWidget {
  const _PlantingLine({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.filled,
    required this.enabled,
    required this.onTap,
  });

  final Key fieldKey;
  final String label;
  final String value;
  final bool filled;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: fieldKey,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: context.premiumTextSecondary,
                  height: 1.2,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: filled ? FontWeight.w600 : FontWeight.w400,
                color: filled
                    ? context.themeAccent
                    : context.premiumTextTertiary,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsetHairline extends StatelessWidget {
  const _InsetHairline();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: PremiumTokens.hairlineThickness,
      color: context.premiumHairline,
    );
  }
}

class _CicloDialog extends StatefulWidget {
  const _CicloDialog({required this.initial});

  final int? initial;

  @override
  State<_CicloDialog> createState() => _CicloDialogState();
}

class _CicloDialogState extends State<_CicloDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final text = widget.initial?.toString() ?? '';
    _controller = TextEditingController(text: text)
      ..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) {
    final days = int.tryParse(raw.trim());
    Navigator.pop(context, days != null && days > 0 ? days : null);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.premiumSurface,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 72, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PremiumTokens.borderRadiusMd),
        side: BorderSide(
          color: context.premiumHairline,
          width: PremiumTokens.hairlineThickness,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('producer-planting-ciclo-input'),
              controller: _controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: context.premiumTextPrimary,
              ),
              cursorColor: context.themeAccent,
              decoration: InputDecoration(
                hintText: 'Dias',
                hintStyle: TextStyle(color: context.premiumTextTertiary),
                border: InputBorder.none,
              ),
              onSubmitted: _submit,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('producer-planting-ciclo-ok'),
                onPressed: () => _submit(_controller.text),
                child: Text(
                  'OK',
                  style: TextStyle(
                    color: context.themeAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _emptyValue(bool canEdit) => canEdit ? 'Adicionar' : '—';

String _subtitle(ProducerCropPlanting planting) {
  return [
    planting.farmName,
    planting.material ?? '',
    planting.cultura ?? '',
    planting.safra ?? '',
  ].map((value) => value.trim()).where((value) => value.isNotEmpty).join(' · ');
}

String _footer(
  ProducerCropPlanting planting,
  DateFormat format,
  SoyManejoCronograma? cronograma,
) {
  final today = DateTime.now();
  final emergenciaIso = cronograma == null
      ? planting.dataEmergencia
      : _isoDate(cronograma.emergencia);
  final emergencia = parseSoyIsoDate(emergenciaIso);
  final dae = soyCalendarAgeDays(emergencia, today);
  final estadio = suggestedEstadioForDae(dae: dae, cultura: planting.cultura);
  if (estadio != null && dae != null) {
    return '${estadio.name} · $dae dias após a emergência';
  }
  final harvest = cronograma?.stages
      .where((s) => s.kind == SoyManejoStageKind.colheita)
      .map((s) => s.date)
      .firstOrNull;
  if (harvest != null) {
    return 'Colheita prevista: ${format.format(harvest)}';
  }
  return producerPlantingPendingMessage(planting);
}

DateTime? _calendarDate(String? iso) {
  final parsed = parseSoyIsoDate(iso);
  if (parsed == null) return null;
  return DateTime(parsed.year, parsed.month, parsed.day);
}

String _isoDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}
