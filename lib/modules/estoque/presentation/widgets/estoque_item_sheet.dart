import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_catalogo.dart';
import '../../domain/estoque_datas.dart';
import '../../domain/estoque_direcao.dart';
import '../../domain/estoque_item.dart';
import '../providers/estoque_providers.dart';

Future<void> showEstoqueItemSheet(
  BuildContext context,
  WidgetRef ref, {
  EstoqueItem? item,
  String? tipoInicial,
}) {
  return showSoloForteSheet<void>(
    context: context,
    builder: (_) => EstoqueItemSheet(item: item, tipoInicial: tipoInicial),
  );
}

class EstoqueItemSheet extends ConsumerStatefulWidget {
  const EstoqueItemSheet({super.key, this.item, this.tipoInicial});

  final EstoqueItem? item;
  final String? tipoInicial;

  @override
  ConsumerState<EstoqueItemSheet> createState() => _EstoqueItemSheetState();
}

class _EstoqueItemSheetState extends ConsumerState<EstoqueItemSheet> {
  late final TextEditingController _nome;
  late final TextEditingController _tipo;
  late final TextEditingController _unidade;
  late final TextEditingController _indicacao;
  late final TextEditingController _dose;
  late final TextEditingController _valor;
  late final TextEditingController _observacao;
  DateTime? _validade;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nome = TextEditingController(text: item?.nome ?? '');
    _tipo = TextEditingController(
      text: item?.tipo ?? widget.tipoInicial?.trim() ?? '',
    );
    _unidade = TextEditingController(text: item?.unidade ?? '');
    _indicacao = TextEditingController(text: item?.indicacao ?? '');
    _dose = TextEditingController(text: item?.dose ?? '');
    _valor = TextEditingController(
      text: item?.valorUnitario == null ? '' : '${item!.valorUnitario}',
    );
    _observacao = TextEditingController(text: item?.observacao ?? '');
    _validade = item?.validade;
  }

  @override
  void dispose() {
    _nome.dispose();
    _tipo.dispose();
    _unidade.dispose();
    _indicacao.dispose();
    _dose.dispose();
    _valor.dispose();
    _observacao.dispose();
    super.dispose();
  }

  Future<void> _escolherValidade() async {
    final agora = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _validade ?? agora,
      firstDate: DateTime(agora.year - 5),
      lastDate: DateTime(agora.year + 20),
      helpText: 'Data de validade',
    );
    if (picked != null) setState(() => _validade = picked);
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final valorTexto = _valor.text.trim().replaceAll(',', '.');
    final valor = valorTexto.isEmpty ? null : double.tryParse(valorTexto);
    if (valorTexto.isNotEmpty && valor == null) {
      _aviso('Informe um valor unitário válido.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await ref
          .read(estoqueRepositoryProvider)
          .salvarItem(
            id: widget.item?.id,
            nome: _nome.text,
            tipo: _tipo.text,
            unidade: _unidade.text,
            validade: _validade,
            indicacao: _indicacao.text,
            dose: _dose.text,
            valorUnitario: valor,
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
    final itens =
        ref.watch(estoqueListaProvider).asData?.value ??
        const <EstoqueItemComSaldo>[];
    final tipos = EstoqueCatalogo.unir(
      itens.map((linha) => linha.item.tipo),
      EstoqueCatalogo.sementesTipos,
    );
    final unidades = EstoqueCatalogo.unir(
      itens.map((linha) => linha.item.unidade),
      EstoqueCatalogo.sementesUnidades,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(
          widget.item == null ? 'Novo insumo' : 'Editar insumo',
          style: TextStyle(
            color: visual.titleColor,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        _campo(visual, controller: _nome, label: 'Produto'),
        const SizedBox(height: 12),
        _sugestoes(
          visual,
          opcoes: tipos,
          atual: _tipo.text,
          ajuda: 'Se a categoria não existir, ela é criada ao salvar.',
          onSelected: (valor) => setState(() => _tipo.text = valor),
        ),
        const SizedBox(height: 8),
        _campo(
          visual,
          controller: _tipo,
          label: 'Categoria',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _sugestoes(
          visual,
          opcoes: unidades,
          atual: _unidade.text,
          ajuda: 'Se a unidade não existir, ela é criada ao salvar.',
          onSelected: (valor) => setState(() => _unidade.text = valor),
        ),
        const SizedBox(height: 8),
        _campo(
          visual,
          controller: _unidade,
          label: 'Unidade',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _campo(
          visual,
          controller: _indicacao,
          label: 'Indicação de uso',
          maxLines: 2,
        ),
        const SizedBox(height: 12),
        _campo(visual, controller: _dose, label: 'Dose recomendada'),
        const SizedBox(height: 12),
        _campo(
          visual,
          controller: _valor,
          label: 'Valor unitário',
          keyboard: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 12),
        _campo(
          visual,
          controller: _observacao,
          label: 'Observação',
          maxLines: 3,
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _escolherValidade,
          child: Text(
            _validade == null
                ? 'Data de validade'
                : 'Validade ${estoqueDataExibicao(_validade!)}',
            style: TextStyle(color: visual.titleColor),
          ),
        ),
        if (_validade != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _validade = null),
              child: Text(
                'Limpar validade',
                style: TextStyle(color: visual.subtitleColor),
              ),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _salvando ? null : _salvar,
          style: FilledButton.styleFrom(
            backgroundColor: visual.ctaBackground,
            foregroundColor: visual.ctaText,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(visual.ctaRadius),
            ),
          ),
          child: Text(_salvando ? 'Salvando' : 'Salvar'),
        ),
      ],
    );
  }

  Widget _sugestoes(
    SoloForteSheetVisuals visual, {
    required List<String> opcoes,
    required String atual,
    required String ajuda,
    required ValueChanged<String> onSelected,
  }) {
    final digitado = atual.trim();
    final criar =
        digitado.isNotEmpty && !EstoqueCatalogo.contem(opcoes, digitado);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final opcao in opcoes)
              ChoiceChip(
                label: Text(opcao),
                selected: digitado.toLowerCase() == opcao.toLowerCase(),
                onSelected: (_) => onSelected(opcao),
              ),
            if (criar)
              ActionChip(
                label: Text('Criar $digitado'),
                onPressed: () => onSelected(digitado),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          ajuda,
          style: TextStyle(color: visual.subtitleColor, fontSize: 12),
        ),
      ],
    );
  }

  Widget _campo(
    SoloForteSheetVisuals visual, {
    required TextEditingController controller,
    required String label,
    int maxLines = 1,
    TextInputType? keyboard,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboard,
      onChanged: onChanged,
      inputFormatters: keyboard == null
          ? null
          : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      style: TextStyle(color: visual.inputText),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: visual.subtitleColor),
        filled: true,
        fillColor: visual.inputFill,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(visual.inputRadius),
          borderSide: BorderSide(color: visual.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(visual.inputRadius),
          borderSide: BorderSide(color: visual.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(visual.inputRadius),
          borderSide: BorderSide(color: visual.focusBorder),
        ),
      ),
    );
  }
}
