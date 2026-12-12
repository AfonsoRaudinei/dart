import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/domain/soy_manejo_schedule.dart';
import '../../../../core/session/local_session_identity.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'producer_plantios_providers.dart';

Future<void> showProducerPlantiosParamsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String farmId,
  required String farmName,
}) async {
  final params = await ref.read(farmSoyManejoParamsProvider(farmId).future);
  if (!context.mounted) return;
  await showSoloForteSheet<void>(
    context: context,
    maxHeightFraction: 0.85,
    builder: (ctx) => _ParamsSheetBody(
      farmId: farmId,
      farmName: farmName,
      initial: params,
      onSaved: () => ref.invalidate(farmSoyManejoParamsProvider(farmId)),
    ),
  );
}

class _ParamsSheetBody extends ConsumerStatefulWidget {
  const _ParamsSheetBody({
    required this.farmId,
    required this.farmName,
    required this.initial,
    required this.onSaved,
  });

  final String farmId;
  final String farmName;
  final SoyManejoParams initial;
  final VoidCallback onSaved;

  @override
  ConsumerState<_ParamsSheetBody> createState() => _ParamsSheetBodyState();
}

class _ParamsSheetBodyState extends ConsumerState<_ParamsSheetBody> {
  late int _emergencia;
  late int _posEmergente;
  late int _fungPrimeiro;
  late int _fungIntervalo;
  late int _antecipacao;
  bool _saving = false;
  String? _error;

  void _restoreDefaults() {
    const d = SoyManejoParams.defaults;
    setState(() {
      _emergencia = d.emergenciaDias;
      _posEmergente = d.posEmergenteDias;
      _fungPrimeiro = d.fungPrimeiroDias;
      _fungIntervalo = d.fungIntervaloDias;
      _antecipacao = d.colheitaAntecipacaoDias;
      _error = null;
    });
  }

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _emergencia = p.emergenciaDias;
    _posEmergente = p.posEmergenteDias;
    _fungPrimeiro = p.fungPrimeiroDias;
    _fungIntervalo = p.fungIntervaloDias;
    _antecipacao = p.colheitaAntecipacaoDias;
  }

  Future<void> _save() async {
    if (_saving) return;
    final values = [
      _emergencia,
      _posEmergente,
      _fungPrimeiro,
      _fungIntervalo,
      _antecipacao,
    ];
    if (values.any((v) => v <= 0)) {
      setState(() => _error = 'Preencha todos os campos com 1 dia ou mais.');
      return;
    }
    setState(() => _error = null);
    setState(() => _saving = true);
    try {
      final userId = LocalSessionIdentity.resolveUserId();
      await ref
          .read(farmSoyManejoParamsStoreProvider)
          .saveParams(
            userId: userId,
            farmId: widget.farmId,
            params: SoyManejoParams(
              emergenciaDias: _emergencia,
              posEmergenteDias: _posEmergente,
              fungPrimeiroDias: _fungPrimeiro,
              fungIntervaloDias: _fungIntervalo,
              colheitaAntecipacaoDias: _antecipacao,
            ),
          );
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível salvar.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // O botão flutuante fica sobre a base do sheet.
      padding: const EdgeInsets.fromLTRB(20, 8, 20, kFabSafeArea),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Parâmetros · ${widget.farmName}',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: context.premiumTextPrimary,
            ),
          ),
          const SizedBox(height: 16),
          _ParamField(
            label: 'Dias até emergência',
            value: _emergencia,
            onChanged: (v) => setState(() => _emergencia = v),
          ),
          _ParamField(
            label: 'Pós-emergente (após emergência)',
            value: _posEmergente,
            onChanged: (v) => setState(() => _posEmergente = v),
          ),
          _ParamField(
            label: '1º fungicida (após pós-emergente)',
            value: _fungPrimeiro,
            onChanged: (v) => setState(() => _fungPrimeiro = v),
          ),
          _ParamField(
            label: 'Intervalo entre fungicidas',
            value: _fungIntervalo,
            onChanged: (v) => setState(() => _fungIntervalo = v),
          ),
          _ParamField(
            label: 'Antecipação colheita/dessecação',
            value: _antecipacao,
            onChanged: (v) => setState(() => _antecipacao = v),
          ),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          TextButton(
            onPressed: _saving ? null : _restoreDefaults,
            child: const Text('Voltar ao padrão'),
          ),
          const SizedBox(height: 4),
          FilledButton(
            key: const Key('producer-plantios-params-save'),
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Salvar'),
          ),
        ],
      ),
    );
  }
}

class _ParamField extends StatefulWidget {
  const _ParamField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_ParamField> createState() => _ParamFieldState();
}

class _ParamFieldState extends State<_ParamField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value}');
  }

  @override
  void didUpdateWidget(covariant _ParamField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        (int.tryParse(_controller.text) ?? 0) != widget.value) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 14,
                color: context.premiumTextSecondary,
              ),
            ),
          ),
          SizedBox(
            width: 72,
            child: TextField(
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              controller: _controller,
              onChanged: (raw) {
                final parsed = int.tryParse(raw.trim());
                // Vazio vira 0 e o salvar avisa, em vez de manter o antigo.
                widget.onChanged(parsed ?? 0);
              },
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: context.premiumTextPrimary,
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}
