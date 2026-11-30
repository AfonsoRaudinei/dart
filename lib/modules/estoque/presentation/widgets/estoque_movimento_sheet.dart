import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../domain/estoque_datas.dart';
import '../../domain/estoque_direcao.dart';
import '../../domain/estoque_item.dart';
import '../providers/estoque_providers.dart';

Future<void> showEstoqueMovimentoSheet(
  BuildContext context,
  WidgetRef ref, {
  required EstoqueItem item,
  required EstoqueDirecao direcao,
}) {
  return showSoloForteSheet<void>(
    context: context,
    builder: (_) => EstoqueMovimentoSheet(item: item, direcaoInicial: direcao),
  );
}

class EstoqueMovimentoSheet extends ConsumerStatefulWidget {
  const EstoqueMovimentoSheet({
    super.key,
    required this.item,
    required this.direcaoInicial,
  });

  final EstoqueItem item;
  final EstoqueDirecao direcaoInicial;

  @override
  ConsumerState<EstoqueMovimentoSheet> createState() =>
      _EstoqueMovimentoSheetState();
}

class _EstoqueMovimentoSheetState extends ConsumerState<EstoqueMovimentoSheet> {
  late EstoqueDirecao _direcao;
  final _quantidade = TextEditingController();
  final _observacao = TextEditingController();
  late DateTime _data;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _direcao = widget.direcaoInicial;
    _data = DateTime.now();
  }

  @override
  void dispose() {
    _quantidade.dispose();
    _observacao.dispose();
    super.dispose();
  }

  Future<void> _escolherData() async {
    final agora = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(agora.year - 10),
      lastDate: DateTime(agora.year + 1),
      helpText: 'Data do movimento',
    );
    if (picked != null) setState(() => _data = picked);
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final quantidade = double.tryParse(
      _quantidade.text.trim().replaceAll(',', '.'),
    );
    if (quantidade == null) {
      _aviso('Informe uma quantidade maior que zero.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await ref
          .read(estoqueRepositoryProvider)
          .salvarMovimento(
            itemId: widget.item.id,
            direcao: _direcao,
            quantidade: quantidade,
            data: _data,
            observacao: _observacao.text,
          );
      await ref.read(estoqueListaProvider.notifier).recarregar();
      if (mounted) Navigator.pop(context);
    } on EstoqueRegraException catch (error) {
      _aviso(error.message);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  void _aviso(String mensagem) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensagem)));
  }

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(
          widget.item.nome,
          style: TextStyle(
            color: visual.titleColor,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<EstoqueDirecao>(
          segments: const [
            ButtonSegment(
              value: EstoqueDirecao.entrada,
              label: Text('Entrada'),
            ),
            ButtonSegment(value: EstoqueDirecao.saida, label: Text('Saída')),
          ],
          selected: {_direcao},
          onSelectionChanged: (selecao) {
            setState(() => _direcao = selecao.first);
          },
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _quantidade,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: TextStyle(color: visual.inputText),
          decoration: InputDecoration(
            labelText: 'Quantidade (${widget.item.unidade})',
            labelStyle: TextStyle(color: visual.subtitleColor),
            filled: true,
            fillColor: visual.inputFill,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(visual.inputRadius),
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _escolherData,
          child: Text(
            'Data ${estoqueDataExibicao(_data)}',
            style: TextStyle(color: visual.titleColor),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _observacao,
          maxLines: 3,
          style: TextStyle(color: visual.inputText),
          decoration: InputDecoration(
            labelText: 'Observação',
            labelStyle: TextStyle(color: visual.subtitleColor),
            filled: true,
            fillColor: visual.inputFill,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _salvando ? null : _salvar,
          style: FilledButton.styleFrom(
            backgroundColor: visual.ctaBackground,
            foregroundColor: visual.ctaText,
          ),
          child: Text(_salvando ? 'Salvando' : 'Lançar'),
        ),
      ],
    );
  }
}
