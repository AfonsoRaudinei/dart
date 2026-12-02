import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../ui/components/premium/premium_segmented_bar.dart';
import '../../data/estoque_repository.dart';
import '../../domain/estoque_datas.dart';
import '../../domain/estoque_direcao.dart';
import '../../domain/estoque_item.dart';
import '../providers/estoque_providers.dart';
import 'estoque_sheet_parts.dart';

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
  bool _extras = false;
  bool _salvando = false;
  String? _aviso;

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
      setState(() => _aviso = 'Digite uma quantidade maior que zero.');
      return;
    }
    setState(() {
      _salvando = true;
      _aviso = null;
    });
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
      if (mounted) setState(() => _aviso = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _aviso = 'Não deu para lançar. Tente de novo.');
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    final saldo = ref
        .watch(estoqueListaProvider)
        .valueOrNull
        ?.where((linha) => linha.item.id == widget.item.id)
        .firstOrNull
        ?.saldo;
    const espaco = SizedBox(height: 12);
    return ListView(
      shrinkWrap: true,
      padding: estoqueSheetPadding(context),
      children: [
        EstoqueSheetTitulo(
          titulo: widget.item.nome,
          apoio: saldo == null
              ? null
              : 'Saldo atual: '
                    '${estoqueRotuloSaldo(saldo, widget.item.unidade)}',
        ),
        PremiumSegmentedBar<EstoqueDirecao>(
          segments: const [
            (value: EstoqueDirecao.entrada, label: 'Entrada'),
            (value: EstoqueDirecao.saida, label: 'Saída'),
          ],
          selected: _direcao,
          onChanged: (direcao) => setState(() {
            _direcao = direcao;
            _aviso = null;
          }),
        ),
        espaco,
        EstoqueSheetGrupo(
          children: [
            TextField(
              controller: _quantidade,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: TextStyle(color: visual.inputText),
              decoration: estoqueCampoDecoracao(
                visual,
                'Quantidade (${widget.item.unidade})',
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _extras = !_extras),
                child: Text(
                  'Outra data ou nota',
                  style: TextStyle(color: visual.titleColor),
                ),
              ),
            ),
            if (_extras) ...[
              EstoqueDataBotao(
                texto: 'Data ${estoqueDataExibicao(_data)}',
                onPressed: _escolherData,
              ),
              espaco,
              TextField(
                controller: _observacao,
                maxLines: 3,
                style: TextStyle(color: visual.inputText),
                decoration: estoqueCampoDecoracao(visual, 'Observação'),
              ),
            ],
          ],
        ),
        if (_aviso != null) EstoqueAviso(_aviso!),
        EstoqueBotaoPrincipal(
          texto: _salvando
              ? 'Salvando'
              : (_direcao == EstoqueDirecao.entrada
                    ? 'Lançar entrada'
                    : 'Lançar saída'),
          onPressed: _salvando ? null : _salvar,
        ),
      ],
    );
  }
}
