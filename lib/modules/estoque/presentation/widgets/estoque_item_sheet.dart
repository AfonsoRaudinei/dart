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
  late final TextEditingController _quantidade;
  late final TextEditingController _indicacao;
  late final TextEditingController _dose;
  late final TextEditingController _valor;
  late final TextEditingController _observacao;
  DateTime? _validade;
  bool _tipoOutra = false;
  bool _unidadeOutra = false;
  bool _detalhes = false;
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
    _quantidade = TextEditingController();
    _indicacao = TextEditingController(text: item?.indicacao ?? '');
    _dose = TextEditingController(text: item?.dose ?? '');
    _valor = TextEditingController(
      text: item?.valorUnitario == null
          ? ''
          : '${item!.valorUnitario}'.replaceAll('.', ','),
    );
    _observacao = TextEditingController(text: item?.observacao ?? '');
    _validade = item?.validade;
    _detalhes = item != null && _temDetalhe(item);
  }

  bool _temDetalhe(EstoqueItem item) {
    return (item.indicacao ?? '').trim().isNotEmpty ||
        (item.dose ?? '').trim().isNotEmpty ||
        item.valorUnitario != null ||
        item.validade != null ||
        (item.observacao ?? '').trim().isNotEmpty;
  }

  @override
  void dispose() {
    _nome.dispose();
    _tipo.dispose();
    _unidade.dispose();
    _quantidade.dispose();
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

  double? _quantidadeInicial() {
    if (widget.item != null) return null;
    final texto = _quantidade.text.trim().replaceAll(',', '.');
    if (texto.isEmpty) return null;
    return double.tryParse(texto);
  }

  Future<void> _salvar() async {
    if (_salvando) return;
    final valorTexto = _valor.text.trim().replaceAll(',', '.');
    final valor = valorTexto.isEmpty ? null : double.tryParse(valorTexto);
    if (valorTexto.isNotEmpty && valor == null) {
      _avisar('Digite o valor com números, como 12,50.');
      return;
    }
    final quantidadeTexto = widget.item == null ? _quantidade.text.trim() : '';
    final quantidadeInicial = _quantidadeInicial();
    if (quantidadeTexto.isNotEmpty && quantidadeInicial == null) {
      _avisar('Digite uma quantidade maior que zero.');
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
            quantidadeInicial: quantidadeInicial,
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

  bool _mostraOutra({
    required bool escolhida,
    required String atual,
    required List<String> opcoes,
  }) {
    if (escolhida) return true;
    final texto = atual.trim();
    return texto.isNotEmpty && !EstoqueCatalogo.contem(opcoes, texto);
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
    final tipoOutra = _mostraOutra(
      escolhida: _tipoOutra,
      atual: _tipo.text,
      opcoes: tipos,
    );
    final unidadeOutra = _mostraOutra(
      escolhida: _unidadeOutra,
      atual: _unidade.text,
      opcoes: unidades,
    );
    const espaco = SizedBox(height: 12);
    return ListView(
      controller: _rolagem,
      padding: estoqueSheetPadding(context),
      children: [
        EstoqueSheetTitulo(
          titulo: widget.item == null ? 'Novo produto' : 'Editar produto',
          apoio: 'Nome, tipo e unidade. O resto pode ficar para depois.',
        ),
        EstoqueSheetGrupo(
          titulo: 'O produto',
          children: [
            _campo(
              visual,
              controller: _nome,
              label: 'Produto',
              autofocus: widget.item == null,
            ),
            espaco,
            _escolha(
              visual,
              opcoes: tipos,
              atual: _tipo.text,
              outra: tipoOutra,
              labelCampo: 'Categoria',
              campo: _tipo,
              onSelected: (valor) => setState(() {
                _tipoOutra = false;
                _tipo.text = valor;
              }),
              onOutra: () => setState(() {
                _tipoOutra = true;
                if (EstoqueCatalogo.contem(tipos, _tipo.text)) {
                  _tipo.text = '';
                }
              }),
            ),
            espaco,
            _escolha(
              visual,
              opcoes: unidades,
              atual: _unidade.text,
              outra: unidadeOutra,
              labelCampo: 'Unidade',
              campo: _unidade,
              onSelected: (valor) => setState(() {
                _unidadeOutra = false;
                _unidade.text = valor;
              }),
              onOutra: () => setState(() {
                _unidadeOutra = true;
                if (EstoqueCatalogo.contem(unidades, _unidade.text)) {
                  _unidade.text = '';
                }
              }),
            ),
            if (widget.item == null) ...[
              espaco,
              _campo(
                visual,
                controller: _quantidade,
                label: 'Quantidade que tem agora',
                keyboard: const TextInputType.numberWithOptions(decimal: true),
              ),
            ],
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _detalhes = !_detalhes),
            child: Text(
              _detalhes ? 'Menos detalhes' : 'Mais detalhes',
              style: TextStyle(color: visual.titleColor),
            ),
          ),
        ),
        if (_detalhes) ...[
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
        ],
        if (_aviso != null) EstoqueAviso(_aviso!),
        EstoqueBotaoPrincipal(
          texto: _salvando ? 'Salvando' : 'Salvar',
          onPressed: _salvando ? null : _salvar,
        ),
      ],
    );
  }

  Widget _escolha(
    SoloForteSheetVisuals visual, {
    required List<String> opcoes,
    required String atual,
    required bool outra,
    required String labelCampo,
    required TextEditingController campo,
    required ValueChanged<String> onSelected,
    required VoidCallback onOutra,
  }) {
    final digitado = atual.trim();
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
                !outra && digitado.toLowerCase() == opcao.toLowerCase(),
                () => onSelected(opcao),
              ),
            _chip(visual, 'Outra', outra, onOutra),
          ],
        ),
        if (outra) ...[
          const SizedBox(height: 12),
          _campo(visual, controller: campo, label: labelCampo),
        ],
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
    bool autofocus = false,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      autofocus: autofocus,
      keyboardType: keyboard,
      inputFormatters: keyboard == null
          ? null
          : [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      style: TextStyle(color: visual.inputText),
      decoration: estoqueCampoDecoracao(visual, label),
    );
  }
}
