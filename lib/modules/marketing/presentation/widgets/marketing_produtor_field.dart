import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/ui/sheets/sheet_client_search_field.dart'
    show filterClientsByQuery;
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../../../core/contracts/i_client_lookup.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../core/contracts/i_farm_lookup.dart';
import '../../../../core/contracts/i_farm_lookup_provider.dart';
import 'novo_case_form_helpers.dart';

/// Uma pergunta só: quem é o produtor.
///
/// Digitar procura nos clientes e, ao mesmo tempo, já vale como nome livre.
/// Com cliente escolhido, o campo vira um cartão com o nome e "Trocar".
class MarketingProdutorField extends ConsumerStatefulWidget {
  const MarketingProdutorField({
    super.key,
    required this.controller,
    required this.clientId,
    required this.onClientChanged,
    this.clientName,
  });

  /// Nome gravado em `produtorFazenda`.
  final TextEditingController controller;
  final String? clientId;

  /// Nome já conhecido do cliente, enquanto a lista não carrega.
  final String? clientName;

  /// Cliente escolhido, ou `null` ao trocar.
  final ValueChanged<ClientSummary?> onClientChanged;

  @override
  ConsumerState<MarketingProdutorField> createState() =>
      _MarketingProdutorFieldState();
}

class _MarketingProdutorFieldState
    extends ConsumerState<MarketingProdutorField> {
  // A lista usa a largura do campo inteiro, com o ícone.
  final _campoKey = GlobalKey();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _trocar() {
    HapticFeedback.selectionClick();
    widget.controller.clear();
    widget.onClientChanged(null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final clientes = ref.watch(_clientesAtivosProvider);
    final lista = clientes.valueOrNull ?? const <ClientSummary>[];
    final id = widget.clientId;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: id == null
          ? _busca(context, lista, falhou: clientes.hasError)
          : _cartao(context, lista.where((c) => c.id == id).firstOrNull),
    );
  }

  Widget _cartao(BuildContext context, ClientSummary? cliente) {
    final v = SoloForteSheetVisuals.of(context);
    final nomeCliente = cliente?.name.trim() ?? widget.clientName?.trim() ?? '';
    final nomeNoCase = marketingEffectiveProdutorFazenda(
      manualProdutor: widget.controller.text,
      selectedClientName: nomeCliente,
    );
    final nome = nomeNoCase.isEmpty ? 'Produtor' : nomeNoCase;
    final cidade = cliente?.city?.trim() ?? '';
    // Nome do case diferente do cadastro: mostra os dois, sem esconder nada.
    final detalhe = nomeCliente.isNotEmpty && nomeCliente != nome
        ? 'Cliente: $nomeCliente'
        : cidade.isEmpty
        ? 'Cliente cadastrado'
        : cidade;
    return Container(
      key: const Key('marketing_produtor_cartao'),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: _decoracao(v),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: v.iconBackground,
            child: Text(
              _iniciais(nome),
              style: TextStyle(
                color: v.iconStroke,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: v.titleColor,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detalhe,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: v.subtitleColor, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: _trocar,
            style: novoCaseGhostOutlinedButtonStyle(
              context,
            ).copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 36))),
            child: const Text('Trocar'),
          ),
        ],
      ),
    );
  }

  Widget _busca(
    BuildContext context,
    List<ClientSummary> clientes, {
    required bool falhou,
  }) {
    final v = SoloForteSheetVisuals.of(context);
    return RawAutocomplete<ClientSummary>(
      textEditingController: widget.controller,
      focusNode: _focusNode,
      displayStringForOption: (c) => c.name,
      optionsBuilder: (valor) => filterClientsByQuery(clientes, valor.text),
      onSelected: (cliente) {
        HapticFeedback.selectionClick();
        _focusNode.unfocus();
        widget.onClientChanged(cliente);
      },
      fieldViewBuilder: (context, controller, focusNode, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: _campoKey,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: _decoracao(v),
              child: novoCaseCampoLinha(
                icon: CupertinoIcons.search,
                controller: controller,
                focusNode: focusNode,
                fieldKey: const Key('marketing_produtor_busca'),
                label: 'Produtor *',
                exemplo: 'Busque um cliente ou digite o nome',
                required: marketingProdutorFieldRequired(
                  clientId: widget.clientId,
                ),
                textCapitalization: TextCapitalization.words,
                // Sobe o campo para a lista caber acima do teclado.
                scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 280),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, valor, _) => Text(
                  _ajuda(valor.text, clientes, falhou: falhou),
                  style: TextStyle(color: v.subtitleColor, fontSize: 12),
                ),
              ),
            ),
          ],
        );
      },
      optionsViewBuilder: (context, onSelected, opcoes) =>
          _opcoes(v, onSelected, opcoes.toList()),
    );
  }

  String _ajuda(
    String texto,
    List<ClientSummary> clientes, {
    required bool falhou,
  }) {
    if (falhou) {
      return 'Não deu para abrir seus clientes agora. Digite o nome do produtor.';
    }
    if (texto.trim().isNotEmpty &&
        filterClientsByQuery(clientes, texto).isEmpty) {
      return 'Não está nos seus clientes. O nome vale só para este case.';
    }
    return 'Escolha um cliente para ver as fazendas dele.';
  }

  Widget _opcoes(
    SoloForteSheetVisuals v,
    AutocompleteOnSelected<ClientSummary> onSelected,
    List<ClientSummary> opcoes,
  ) {
    final largura =
        (_campoKey.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .width ??
        280.0;
    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 6,
        color: v.cardBackground,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(v.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: 232,
            minWidth: largura,
            maxWidth: largura,
          ),
          child: ListView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemCount: opcoes.length,
            itemBuilder: (context, i) {
              final cliente = opcoes[i];
              final cidade = cliente.city?.trim() ?? '';
              return InkWell(
                onTap: () => onSelected(cliente),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: v.iconBackground,
                        child: Text(
                          _iniciais(cliente.name),
                          style: TextStyle(
                            color: v.iconStroke,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cliente.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: v.titleColor,
                                fontSize: 14,
                              ),
                            ),
                            if (cidade.isNotEmpty)
                              Text(
                                cidade,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: v.subtitleColor,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  BoxDecoration _decoracao(SoloForteSheetVisuals v) => BoxDecoration(
    color: v.cardBackground,
    borderRadius: BorderRadius.circular(v.cardRadius),
    border: Border.all(color: v.cardBorder),
    boxShadow: v.cardShadows,
  );
}

/// Fazendas do cliente escolhido, para preencher o campo com um toque.
/// Sem cliente, sem fazenda ou com erro, não ocupa espaço.
class MarketingFazendaSugestoes extends ConsumerWidget {
  const MarketingFazendaSugestoes({
    super.key,
    required this.clientId,
    required this.controller,
  });

  final String? clientId;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = clientId?.trim() ?? '';
    if (id.isEmpty) return const SizedBox.shrink();
    final fazendas =
        ref.watch(_fazendasDoClienteProvider(id)).valueOrNull ??
        const <FarmSummary>[];
    final nomes = {
      for (final f in fazendas)
        if (f.name.trim().isNotEmpty) f.name.trim(),
    };
    if (nomes.isEmpty) return const SizedBox.shrink();
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, valor, _) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: NovoCaseSugestoes(
          opcoes: nomes.toList(),
          selecionada: valor.text.trim(),
          onTap: (nome) => controller.text = nome,
        ),
      ),
    );
  }
}

String _iniciais(String nome) {
  final partes = nome
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (partes.isEmpty) return '';
  final primeira = partes.first.characters.first;
  if (partes.length == 1) return primeira.toUpperCase();
  return '$primeira${partes.last.characters.first}'.toUpperCase();
}

final _clientesAtivosProvider = FutureProvider.autoDispose<List<ClientSummary>>(
  (ref) => ref.watch(clientLookupProvider).listAtivos(),
);

final _fazendasDoClienteProvider = FutureProvider.autoDispose
    .family<List<FarmSummary>, String>(
      (ref, clientId) async =>
          ref.watch(iFarmLookupProvider).getFarmsByClient(clientId),
    );
