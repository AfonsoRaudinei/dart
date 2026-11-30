import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../constants/layout_constants.dart';
import '../../contracts/i_soy_manejo_confirmations_provider.dart';
import '../../domain/soy_manejo_confirmation.dart';
import '../../domain/soy_manejo_schedule.dart';
import '../../domain/soy_phenology.dart';
import '../sheets/solo_forte_sheet_visuals.dart';
import '../sheets/soloforte_sheet.dart';

/// Cronograma do talhão com confirmação por ação. ADR-068.
///
/// Usado por produtor e consultor. Não edita plantio, ciclo nem desenho.
Future<void> showSoyManejoSheet({
  required BuildContext context,
  required String drawingId,
  required String title,
  required String cycleKey,
  required SoyManejoCronograma? cronograma,
  required String pendingMessage,
  String subtitle = '',
}) {
  return showSoloForteSheet<void>(
    context: context,
    maxHeightFraction: 0.9,
    builder: (_) => SoyManejoSheetBody(
      drawingId: drawingId,
      title: title,
      subtitle: subtitle,
      cycleKey: cycleKey,
      cronograma: cronograma,
      pendingMessage: pendingMessage,
    ),
  );
}

class SoyManejoSheetBody extends ConsumerStatefulWidget {
  const SoyManejoSheetBody({
    super.key,
    required this.drawingId,
    required this.title,
    required this.cycleKey,
    required this.cronograma,
    required this.pendingMessage,
    this.subtitle = '',
    this.today,
  });

  final String drawingId;
  final String title;
  final String subtitle;
  final String cycleKey;
  final SoyManejoCronograma? cronograma;
  final String pendingMessage;

  /// Só para teste. Null usa o dia de hoje.
  final DateTime? today;

  @override
  ConsumerState<SoyManejoSheetBody> createState() => _SoyManejoSheetBodyState();
}

class _SoyManejoSheetBodyState extends ConsumerState<SoyManejoSheetBody> {
  final _editing = <SoyManejoStageKind>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  /// Traz as respostas do outro lado sem travar a abertura da tela.
  Future<void> _refresh() async {
    if (!mounted) return;
    try {
      await ref.read(soyManejoConfirmationsProvider).refresh();
    } catch (_) {
      return;
    }
    if (mounted) ref.invalidate(soyManejoConfirmationBookProvider);
  }

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final visuals = SoloForteSheetVisuals.of(context);
    final book =
        ref.watch(soyManejoConfirmationBookProvider).value ??
        SoyManejoConfirmationBook.empty();
    final stages = widget.cronograma?.stages ?? const <SoyManejoStage>[];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: ListView(
        shrinkWrap: true,
        // O botão flutuante fica sobre a base do sheet.
        padding: const EdgeInsets.fromLTRB(20, 8, 20, kFabSafeArea),
        children: [
          Text(
            widget.title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: visuals.titleColor,
            ),
          ),
          if (widget.subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.subtitle,
              style: TextStyle(fontSize: 13, color: visuals.subtitleColor),
            ),
          ],
          const SizedBox(height: 14),
          if (stages.isEmpty)
            Text(
              widget.pendingMessage,
              style: TextStyle(color: visuals.subtitleColor),
            )
          else
            for (final stage in stages)
              _stageTile(visuals, book, stage),
        ],
      ),
    );
  }

  Widget _stageTile(
    SoloForteSheetVisuals visuals,
    SoyManejoConfirmationBook book,
    SoyManejoStage stage,
  ) {
    final history = book.history(
      drawingId: widget.drawingId,
      cycleKey: widget.cycleKey,
      stage: stage.kind,
    );
    final latest = history.isEmpty ? null : history.first;
    final status = soyManejoStatus(
      latest: latest,
      stageDate: stage.date,
      today: _today,
    );
    final showButtons = latest == null || _editing.contains(stage.kind);
    final isEmergence = stage.kind == SoyManejoStageKind.emergencia;
    final format = DateFormat('dd/MM/yyyy');

    return Container(
      key: Key('soy-manejo-${stage.kind.name}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        border: Border.all(color: visuals.inputBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  stage.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: visuals.titleColor,
                  ),
                ),
              ),
              Text(
                format.format(stage.date),
                style: TextStyle(color: visuals.titleColor),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _StatusChip(
                label: soyManejoStatusLabel(status, stage.kind),
                color: soyManejoStatusColor(
                  status,
                  stageDate: stage.date,
                  today: _today,
                ),
              ),
              const Spacer(),
              Text(
                'DAP ${stage.dap} · DAE ${stage.dae}',
                style: TextStyle(fontSize: 12, color: visuals.subtitleColor),
              ),
            ],
          ),
          if (latest != null) ...[
            const SizedBox(height: 6),
            Text(
              _answerLine(latest, stage.kind),
              style: TextStyle(fontSize: 13, color: visuals.subtitleColor),
            ),
          ],
          if (showButtons)
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  key: Key('soy-manejo-done-${stage.kind.name}'),
                  onPressed: _busy ? null : () => _confirmDone(stage),
                  child: Text(isEmergence ? 'Já emergiu' : 'Foi feita'),
                ),
                TextButton(
                  key: Key('soy-manejo-not-done-${stage.kind.name}'),
                  onPressed: _busy ? null : () => _confirmNotDone(stage),
                  child: Text(isEmergence ? 'Não emergiu' : 'Não foi feita'),
                ),
              ],
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: Key('soy-manejo-edit-${stage.kind.name}'),
                onPressed: () => setState(() => _editing.add(stage.kind)),
                child: const Text('Corrigir resposta'),
              ),
            ),
          if (history.length > 1)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: Text(
                  'Respostas anteriores (${history.length - 1})',
                  style: TextStyle(fontSize: 12, color: visuals.subtitleColor),
                ),
                children: [
                  for (final older in history.skip(1))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        _answerLine(older, stage.kind),
                        style: TextStyle(
                          fontSize: 12,
                          color: visuals.subtitleColor,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _answerLine(SoyManejoConfirmation answer, SoyManejoStageKind kind) {
    final done = parseSoyIsoDate(answer.doneDate);
    final reason = answer.reason?.trim() ?? '';
    final status = answer.done
        ? SoyManejoStatus.feita
        : SoyManejoStatus.naoFeita;
    final what = [
      soyManejoStatusLabel(status, kind),
      if (done != null) 'em ${DateFormat('dd/MM/yyyy').format(done)}',
    ].join(' ');
    return [
      what,
      if (reason.isNotEmpty) 'Motivo: $reason',
      'Respondido por ${_author(answer)} em '
          '${DateFormat('dd/MM/yyyy HH:mm').format(answer.answeredAt.toLocal())}',
    ].join('\n');
  }

  String _author(SoyManejoConfirmation answer) {
    if (answer.answeredBy ==
        ref.read(soyManejoConfirmationsProvider).currentUserId) {
      return 'você';
    }
    final name = answer.answeredByName.trim();
    final role = answer.answeredByRole.trim().toLowerCase();
    if (name.isEmpty) {
      return role.isEmpty ? 'outra conta' : 'seu $role';
    }
    return role.isEmpty ? name : '$name ($role)';
  }

  Future<void> _confirmDone(SoyManejoStage stage) async {
    final today = DateUtils.dateOnly(_today);
    final plantio = DateUtils.dateOnly(widget.cronograma!.plantio);
    final picked = await showDatePicker(
      context: context,
      helpText: stage.kind == SoyManejoStageKind.emergencia
          ? 'Quando emergiu?'
          : 'Quando foi feita?',
      initialDate: today,
      firstDate: plantio.isAfter(today) ? today : plantio,
      lastDate: today,
    );
    if (picked == null) return;
    await _save(
      stage,
      done: true,
      doneDate: DateFormat('yyyy-MM-dd').format(picked),
    );
  }

  Future<void> _confirmNotDone(SoyManejoStage stage) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(stageLabel: stage.label),
    );
    if (reason == null) return;
    await _save(stage, done: false, reason: reason);
  }

  Future<void> _save(
    SoyManejoStage stage, {
    required bool done,
    String? doneDate,
    String? reason,
  }) async {
    if (!mounted || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(soyManejoConfirmationsProvider)
          .answer(
            drawingId: widget.drawingId,
            cycleKey: widget.cycleKey,
            stage: stage.kind,
            done: done,
            doneDate: doneDate,
            reason: reason,
          );
      if (!mounted) return;
      _editing.remove(stage.kind);
      ref.invalidate(soyManejoConfirmationBookProvider);
      await _refresh();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não deu para salvar a resposta. Tente de novo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

String soyManejoStatusLabel(SoyManejoStatus status, SoyManejoStageKind kind) {
  final isEmergence = kind == SoyManejoStageKind.emergencia;
  return switch (status) {
    SoyManejoStatus.programada => 'Programada',
    SoyManejoStatus.aguardando => 'Aguardando confirmação',
    SoyManejoStatus.feita => isEmergence ? 'Emergiu' : 'Feita',
    SoyManejoStatus.naoFeita => isEmergence ? 'Não emergiu' : 'Não feita',
  };
}

/// Fundo claro com texto escuro: legível nos três temas de sheet.
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1F2937),
        ),
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.stageLabel});

  final String stageLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.stageLabel}: marcar que não aconteceu?'),
      content: TextField(
        key: const Key('soy-manejo-reason'),
        controller: _controller,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        TextButton(
          key: const Key('soy-manejo-reason-save'),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}
