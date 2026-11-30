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
import 'estoque_sheet_parts.dart';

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
  String? _aviso;
  final _rolagem = ScrollController();

  /// O aviso empurra o Salvar para baixo; a janela rola para ele seguir à vista.
  void _avisar(String mensagem) {
    setState(() => _aviso = mensagem);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_rolagem.hasClients) return;
      _rolagem.animateTo(
        _rolagem.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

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
      text: item?.valorUnitario == null
          ? ''
          : '${item!.valorUnitario}'.replaceAll('.', ','),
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
    _rolagem.dispose();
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
      _avisar('Digite o valor com números, como 12,50.');
      return;
    }
    setState(() {
      _salvando = true;
      _aviso = null;
    });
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
      if (mounted) _avisar(error.message);
    } catch (_) {
      if (mounted) {
        _avisar('Não deu para salvar. Tente de novo.');
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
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
    const espaco = SizedBox(height: 12);
    return ListView(
      controller: _rolagem,
      padding: estoqueSheetPadding(context),
      children: [
        EstoqueSheetTitulo(
          titulo: widget.item == null ? 'Novo insumo' : 'Editar insumo',
          apoio: 'Produto, categoria e unidade são obrigatórios.',
        ),
        EstoqueSheetGrupo(
          titulo: 'O produto',
          children: [
            _campo(visual, controller: _nome, label: 'Produto'),
            espaco,
            _sugestoes(
              visual,
              opcoes: tipos,
              ajuda: 'Se a categoria não existir, ela é criada ao salvar.',
              atual: _tipo.text,
              onSelected: (valor) => setState(() => _tipo.text = valor),
            ),
            espaco,
            _campo(
              visual,
              controller: _tipo,
              label: 'Categoria',
              onChanged: (_) => setState(() {}),
            ),
            espaco,
            _sugestoes(
              visual,
              opcoes: unidades,
              ajuda: 'Se a unidade não existir, ela é criada ao salvar.',
              atual: _unidade.text,
              onSelected: (valor) => setState(() => _unidade.text = valor),
            ),
            espaco,
            _campo(
              visual,
              controller: _unidade,
              label: 'Unidade',
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        EstoqueSheetGrupo(
          titulo: 'Como usar',
          children: [
            _campo(
              visual,
              controller: _indicacao,
              label: 'Indicação de uso',
              maxLines: 2,
            ),
            espaco,
            _campo(visual, controller: _dose, label: 'Dose recomendada'),
          ],
        ),
        EstoqueSheetGrupo(
          titulo: 'Valor e validade',
          children: [
            _campo(
              visual,
              controller: _valor,
              label: 'Valor unitário',
              keyboard: const TextInputType.numberWithOptions(decimal: true),
            ),
            espaco,
            EstoqueDataBotao(
              texto: _validade == null
                  ? 'Data de validade'
                  : 'Validade ${estoqueDataExibicao(_validade!)}',
              onPressed: _escolherValidade,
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
            espaco,
            _campo(
              visual,
              controller: _observacao,
              label: 'Observação',
              maxLines: 3,
            ),
          ],
        ),
        if (_aviso != null) EstoqueAviso(_aviso!),
        EstoqueBotaoPrincipal(
          texto: _salvando ? 'Salvando' : 'Salvar',
          onPressed: _salvando ? null : _salvar,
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
              _chip(
                visual,
                opcao,
                digitado.toLowerCase() == opcao.toLowerCase(),
                () => onSelected(opcao),
              ),
            if (criar)
              ActionChip(
                avatar: Icon(Icons.add, size: 16, color: visual.titleColor),
                label: Text('Criar $digitado'),
                labelStyle: TextStyle(color: visual.titleColor),
                backgroundColor: visual.inputFill,
                side: BorderSide(color: visual.focusBorder),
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

  Widget _chip(
    SoloForteSheetVisuals visual,
    String opcao,
    bool marcado,
    VoidCallback onSelected,
  ) {
    return ChoiceChip(
      label: Text(opcao),
      selected: marcado,
      showCheckmark: false,
      labelStyle: TextStyle(
        color: visual.titleColor,
        fontWeight: marcado ? FontWeight.w600 : FontWeight.w400,
      ),
      backgroundColor: visual.inputFill,
      selectedColor: visual.chipBorderActive.withValues(alpha: 0.14),
      side: BorderSide(
        color: marcado ? visual.chipBorderActive : visual.chipBorderInactive,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(visual.chipRadius),
      ),
      onSelected: (_) => onSelected(),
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
      decoration: estoqueCampoDecoracao(visual, label),
    );
  }
}
