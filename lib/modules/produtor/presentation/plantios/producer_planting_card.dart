import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/contracts/i_producer_crop_calendar.dart';
import '../../../../core/contracts/i_producer_crop_calendar_provider.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/domain/soy_phenology.dart';
import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'producer_plantios_providers.dart';
import 'producer_plantios_schedule_sheet.dart';

class ProducerPlantingCard extends ConsumerStatefulWidget {
  const ProducerPlantingCard({
    super.key,
    required this.planting,
    required this.params,
  });

  final ProducerCropPlanting planting;
  final SoyManejoParams params;

  @override
  ConsumerState<ProducerPlantingCard> createState() =>
      _ProducerPlantingCardState();
}

class _ProducerPlantingCardState extends ConsumerState<ProducerPlantingCard> {
  bool _busy = false;

  ProducerCropPlanting get planting => widget.planting;

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');
    final subtitle = _subtitle(planting);
    final plantio = producerCalendarDate(planting.dataPlantio);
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
                    'producer-planting-cultivar-${planting.fieldId}',
                  ),
                  label: 'Cultivar',
                  value:
                      planting.material ??
                      _emptyValue(planting.cultivarEditable),
                  filled: planting.material != null,
                  enabled: planting.cultivarEditable && !_busy,
                  onTap: _editCultivar,
                  onClear: () => _save(material: ''),
                ),
                const _InsetHairline(),
                _PlantingLine(
                  fieldKey: Key(
                    'producer-planting-plantio-${planting.fieldId}',
                  ),
                  label: 'Plantio',
                  value: plantio == null
                      ? _emptyValue(planting.plantioEditable)
                      : dateFormat.format(plantio),
                  filled: plantio != null,
                  enabled: planting.plantioEditable && !_busy,
                  onTap: _editPlantio,
                  onClear: () => _save(dataPlantio: ''),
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
                      ? _emptyValue(planting.cicloEditable)
                      : '${planting.cicloDias} dias',
                  filled: planting.cicloDias != null,
                  enabled: planting.cicloEditable && !_busy,
                  onTap: _editCiclo,
                  onClear: () => _save(cicloDias: ''),
                ),
                if (planting.informedByProducer) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Com dados informados por você.',
                    style: TextStyle(
                      fontSize: 12,
                      color: context.premiumTextTertiary,
                    ),
                  ),
                ],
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
    if (_busy) return;
    _busy = true;
    unawaited(HapticFeedback.selectionClick());
    try {
      final current = producerCalendarDate(planting.dataPlantio);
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
    if (_busy) return;
    _busy = true;
    unawaited(HapticFeedback.selectionClick());
    try {
      final days = await showDialog<String>(
        context: context,
        builder: (context) => _ValueDialog(
          initial: planting.cicloDias?.toString() ?? '',
          hint: 'Dias',
          inputKey: const Key('producer-planting-ciclo-input'),
          okKey: const Key('producer-planting-ciclo-ok'),
          digitsOnly: true,
        ),
      );
      if (!mounted || days == null || days.isEmpty) return;
      await _save(cicloDias: days);
    } finally {
      _release();
    }
  }

  Future<void> _editCultivar() async {
    if (_busy) return;
    _busy = true;
    unawaited(HapticFeedback.selectionClick());
    try {
      final name = await showDialog<String>(
        context: context,
        builder: (context) => _ValueDialog(
          initial: planting.material ?? '',
          hint: 'Nome da cultivar',
          inputKey: const Key('producer-planting-cultivar-input'),
          okKey: const Key('producer-planting-cultivar-ok'),
        ),
      );
      if (!mounted || name == null || name.isEmpty) return;
      await _save(material: name);
    } finally {
      _release();
    }
  }

  Future<void> _save({
    String? dataPlantio,
    String? cicloDias,
    String? material,
  }) async {
    try {
      await ref
          .read(producerCropCalendarProvider)
          .savePlanting(
            fieldId: planting.fieldId,
            dataPlantio: dataPlantio,
            cicloDias: cicloDias,
            material: material,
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
    this.onClear,
  });

  final Key fieldKey;
  final String label;
  final String value;
  final bool filled;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onClear;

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
            if (filled && enabled && onClear != null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: InkWell(
                  onTap: onClear,
                  child: Icon(
                    Icons.close,
                    size: 18,
                    semanticLabel: 'Limpar $label',
                    color: context.premiumTextTertiary,
                  ),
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

class _ValueDialog extends StatefulWidget {
  const _ValueDialog({
    required this.initial,
    required this.hint,
    required this.inputKey,
    required this.okKey,
    this.digitsOnly = false,
  });

  final String initial;
  final String hint;
  final Key inputKey;
  final Key okKey;
  final bool digitsOnly;

  @override
  State<_ValueDialog> createState() => _ValueDialogState();
}

class _ValueDialogState extends State<_ValueDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initial.length,
      );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String raw) => Navigator.pop(context, raw.trim());

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: context.premiumSurface,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 24),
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
              key: widget.inputKey,
              controller: _controller,
              autofocus: true,
              keyboardType: widget.digitsOnly
                  ? TextInputType.number
                  : TextInputType.text,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                if (widget.digitsOnly) FilteringTextInputFormatter.digitsOnly,
              ],
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: context.premiumTextPrimary,
              ),
              cursorColor: context.themeAccent,
              decoration: InputDecoration(
                hintText: widget.hint,
                hintStyle: TextStyle(color: context.premiumTextTertiary),
                border: InputBorder.none,
              ),
              onSubmitted: _submit,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: widget.okKey,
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

DateTime? producerCalendarDate(String? iso) {
  final parsed = parseSoyIsoDate(iso);
  if (parsed == null) return null;
  return DateTime(parsed.year, parsed.month, parsed.day);
}

String _isoDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}
