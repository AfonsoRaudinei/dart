import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:soloforte_app/core/ui/sheets/widgets/sheet_action_button.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/contracts/i_client_lookup.dart';
import '../../../../core/contracts/i_client_lookup_provider.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../domain/entities/avaliacao_item.dart';
import '../../domain/marketing_pin_foto.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/entities/parametro_comparativo.dart';
import '../../domain/enums/case_tipo.dart';
import '../../domain/enums/plano_marketing.dart';
import '../../domain/enums/produtividade_unidade.dart';
import '../../domain/marketing_visibility_policy.dart';
import '../../../planos/domain/entities/user_plan.dart';
import '../../../planos/presentation/providers/plano_providers.dart';
import '../providers/marketing_providers.dart';
import 'case_selectors_widget.dart';
import 'edit_case_resultado_fields.dart';
import 'edit_case_sanitize.dart';
import 'marketing_client_selector.dart';
import 'novo_case_antes_depois_section.dart';
import 'novo_case_form_helpers.dart';
import '../models/novo_case_comparacao.dart';

class EditCaseSheet extends ConsumerStatefulWidget {
  final MarketingCase caso;
  final VoidCallback onClose;
  final Future<void> Function(MarketingCase) onSalvar;

  const EditCaseSheet({
    super.key,
    required this.caso,
    required this.onClose,
    required this.onSalvar,
  });

  @override
  ConsumerState<EditCaseSheet> createState() => _EditCaseSheetState();
}

class _EditCaseSheetState extends ConsumerState<EditCaseSheet> {
  final _formKey = GlobalKey<FormState>();
  final _produtorCtrl = TextEditingController();
  final _fazendaCtrl = TextEditingController();
  final _localizacaoCtrl = TextEditingController();
  final _produtoCtrl = TextEditingController();
  final _produtividadeCtrl = TextEditingController();
  final _nomeVendedorCtrl = TextEditingController();
  final _telefoneCtrl = TextEditingController();
  final _nomeTalhaoCtrl = TextEditingController();
  final _tamanhoHaCtrl = TextEditingController();
  final _conclusaoCtrl = TextEditingController();
  final _conclusaoTecnicaCtrl = TextEditingController();

  late final EditCaseResultadoForm _resultado;
  late final CaseTipo _tipo;
  PlanoMarketing? _visibilidade;
  ProdutividadeUnidade? _produtividadeUnidade;
  String? _clientId;
  String? _selectedClientNameForFallback;
  List<String> _fotosResultado = const [];
  final _uuid = const Uuid();
  List<NovoCaseComparacao> _comparacoes = [];
  ModoComparativoAvaliacao _modo = ModoComparativoAvaliacao.antesDepois;
  String? _fotoPinUrl;
  bool _hasConclusao = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final caso = widget.caso;
    _tipo = caso.tipo;
    _visibilidade = MarketingVisibilityPolicy.metalAtivoNaUi(caso);
    _clientId = caso.clientId;
    _produtividadeUnidade = caso.produtividadeUnidade;
    _produtorCtrl.text = caso.produtorFazenda;
    _fazendaCtrl.text = caso.fazendaNome ?? '';
    _localizacaoCtrl.text = caso.localizacaoTexto;
    _produtoCtrl.text = caso.produtoUtilizado;
    _produtividadeCtrl.text = caso.produtividadeValor?.toString() ?? '';
    _nomeVendedorCtrl.text = caso.nomeVendedor ?? '';
    _telefoneCtrl.text = caso.telefoneVendedor ?? '';
    _nomeTalhaoCtrl.text = caso.nomeTalhao ?? '';
    _tamanhoHaCtrl.text = caso.tamanhoHa?.toString() ?? '';
    _conclusaoCtrl.text = caso.conclusao ?? '';
    _conclusaoTecnicaCtrl.text = caso.conclusaoTecnica ?? '';
    _hasConclusao = _conclusaoTecnicaCtrl.text.trim().isNotEmpty;
    _fotosResultado = caso.fotosResultadoEfetivas;
    _resultado = EditCaseResultadoForm(caso);
    if (_tipo == CaseTipo.antesDepois) {
      _comparacoes = _comparacoesDoCase(caso);
      _modo = inferirModoComparativo(_comparacoes);
      _fotoPinUrl = primeiraFotoPin(caso.avaliacoesLivres);
    }
    _hydrateSelectedClientNameFallback();
  }

  /// Blocos de `avaliacoes_json`. Um bloco "tem conteúdo" com ao menos uma
  /// foto (A/B/C) ou um parâmetro com título. Se nenhum tem e o legado
  /// (`foto_antes_url`/`foto_depois_url`/`parametros_json`) está preenchido,
  /// o legado forma a Comparação 1 — herdando id e texto do primeiro bloco,
  /// se houver (bloco só com texto não perde a observação). Demais blocos
  /// seguem como estão.
  List<NovoCaseComparacao> _comparacoesDoCase(MarketingCase caso) {
    final itens = caso.avaliacoesLivres;
    final fotoAntes = _urlOuNull(caso.fotoAntesUrl);
    final fotoDepois = _urlOuNull(caso.fotoDepoisUrl);
    final parametros = caso.parametros;
    final legadoPreenchido =
        fotoAntes != null || fotoDepois != null || parametros.isNotEmpty;
    if (itens.isNotEmpty &&
        (itens.any(_blocoTemConteudo) || !legadoPreenchido)) {
      return [for (final item in itens) _comparacaoDoItem(item)];
    }
    final primeiro = itens.firstOrNull;
    return [
      NovoCaseComparacao(
        id: primeiro == null || primeiro.id.isEmpty ? _uuid.v4() : primeiro.id,
        fotoAntesUrl: fotoAntes,
        fotoDepoisUrl: fotoDepois,
        texto: primeiro?.observacoes ?? '',
        parametros: parametros,
      ),
      for (final item in itens.skip(1)) _comparacaoDoItem(item),
    ];
  }

  bool _blocoTemConteudo(AvaliacaoItem item) =>
      item.parametros.any((p) => p.titulo.trim().isNotEmpty) ||
      [
        item.fotoLadoAPath,
        item.fotoLadoBPath,
        item.fotoLadoCPath,
      ].any((foto) => _urlOuNull(foto) != null);

  NovoCaseComparacao _comparacaoDoItem(AvaliacaoItem item) {
    final fotoB = _urlOuNull(item.fotoLadoBPath);
    final fotoC = _urlOuNull(item.fotoLadoCPath);
    final temB = fotoB != null || item.nomeLadoB.trim().isNotEmpty;
    final temC = fotoC != null || item.nomeLadoC != null;
    return NovoCaseComparacao(
      id: item.id.isEmpty ? _uuid.v4() : item.id,
      fotos: [
        NovoCaseFotoSlot(
          rotulo: item.nomeLadoA,
          url: _urlOuNull(item.fotoLadoAPath),
        ),
        if (temB || temC) NovoCaseFotoSlot(rotulo: item.nomeLadoB, url: fotoB),
        if (temC) NovoCaseFotoSlot(rotulo: item.nomeLadoC ?? '', url: fotoC),
      ],
      texto: item.observacoes ?? '',
      parametros: item.parametros,
    );
  }

  Future<void> _hydrateSelectedClientNameFallback() async {
    final clientId = _clientId;
    if (clientId == null) return;
    final client = await ref.read(clientLookupProvider).findById(clientId);
    if (!mounted || client == null) return;
    setState(() => _selectedClientNameForFallback = client.name.trim());
  }

  @override
  void dispose() {
    _produtorCtrl.dispose();
    _fazendaCtrl.dispose();
    _localizacaoCtrl.dispose();
    _produtoCtrl.dispose();
    _produtividadeCtrl.dispose();
    _nomeVendedorCtrl.dispose();
    _telefoneCtrl.dispose();
    _nomeTalhaoCtrl.dispose();
    _tamanhoHaCtrl.dispose();
    _conclusaoCtrl.dispose();
    _conclusaoTecnicaCtrl.dispose();
    _resultado.dispose();
    super.dispose();
  }

  Future<void> _handleSalvar() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    if (_tipo == CaseTipo.avaliacao && _nomeTalhaoCtrl.text.trim().isEmpty) {
      _showError('Preencha o nome do talhão.');
      return;
    }

    if (_tipo == CaseTipo.resultado && _fotosResultado.isEmpty) {
      _showError('Foto principal obrigatória para o tipo Resultado.');
      return;
    }
    final resultado = _tipo == CaseTipo.resultado;
    if (resultado && !_resultado.roiValido) {
      _showError('Preencha os dados de ROI do resultado.');
      return;
    }
    if (_tipo == CaseTipo.antesDepois) {
      if (!_comparacoes.first.temAlgumaFoto) {
        _showError('Adicione pelo menos uma foto na Comparação 1.');
        return;
      }
      if (!_validateComparacoesParametros()) return;
    }

    final produtividadeValor = _parseDouble(_produtividadeCtrl.text);
    final tamanhoHa = _parseDouble(_tamanhoHaCtrl.text);
    final produtividadeUnidade = produtividadeValor == null
        ? null
        : (_produtividadeUnidade ?? ProdutividadeUnidade.scHa);

    setState(() => _isSaving = true);
    HapticFeedback.mediumImpact();

    final casoOriginal = widget.caso;
    final plan =
        ref.read(planoAtivoProvider).valueOrNull ?? UserPlan.free(userId: '');
    final seletorTravado = MarketingVisibilityPolicy.seletorTotalmenteTravado(
      plan,
    );
    final antesDepois = _tipo == CaseTipo.antesDepois;
    final avaliacoes = antesDepois
        ? _avaliacoesDasComparacoes(casoOriginal)
        : const <AvaliacaoItem>[];
    final fotosPrimeira = antesDepois
        ? _urlsPreenchidas(_comparacoes.first)
        : const <String>[];
    final parametrosPrimeira = antesDepois
        ? _comparacoes.first.parametros
        : const <ParametroComparativo>[];
    final updatedCase = MarketingCase(
      id: casoOriginal.id,
      tipo: _tipo,
      visibilidade:
          _visibilidade ?? MarketingVisibilityPolicy.valorTecnicoSemSelecaoUi(),
      lat: casoOriginal.lat,
      lng: casoOriginal.lng,
      localizacaoTexto: resultado
          ? casoOriginal.localizacaoTexto
          : _localizacaoCtrl.text.trim(),
      produtorFazenda: marketingEffectiveProdutorFazenda(
        manualProdutor: _produtorCtrl.text,
        selectedClientName: _selectedClientNameForFallback,
      ),
      fazendaNome: _trimmedOrNull(_fazendaCtrl.text),
      produtoUtilizado: _produtoCtrl.text.trim(),
      dataCase: casoOriginal.dataCase,
      produtividadeValor: produtividadeValor,
      produtividadeUnidade: produtividadeUnidade,
      nomeVendedor: _trimmedOrNull(_nomeVendedorCtrl.text),
      telefoneVendedor: _trimmedOrNull(_telefoneCtrl.text),
      descricao: casoOriginal.descricao,
      fotoPrincipalUrl: _fotosResultado.firstOrNull,
      fotosResultado: _fotosResultado,
      quantidadeProduzida: casoOriginal.quantidadeProduzida,
      prodSemProduto: casoOriginal.prodSemProduto,
      prodComProduto: casoOriginal.prodComProduto,
      unidadeProdutividade: casoOriginal.unidadeProdutividade,
      custoProdutoPorHa: casoOriginal.custoProdutoPorHa,
      valorGrao: casoOriginal.valorGrao,
      clientId: _clientId,
      ownerUserId: casoOriginal.ownerUserId,
      sourceCaseId: casoOriginal.sourceCaseId,
      drawingId: casoOriginal.drawingId,
      testeExecucaoId: casoOriginal.testeExecucaoId,
      liberadoEm: casoOriginal.liberadoEm,
      publicoAte: casoOriginal.publicoAte,
      fotoAntesUrl: antesDepois
          ? (fotosPrimeira.isNotEmpty ? fotosPrimeira.first : null)
          : casoOriginal.fotoAntesUrl,
      fotoDepoisUrl: antesDepois
          ? (fotosPrimeira.length > 1 ? fotosPrimeira[1] : null)
          : casoOriginal.fotoDepoisUrl,
      ganhoProdutividade: casoOriginal.ganhoProdutividade,
      economiaGerada: casoOriginal.economiaGerada,
      parametrosJson: antesDepois
          ? (parametrosPrimeira.isEmpty
                ? null
                : jsonEncode(
                    parametrosPrimeira.map((p) => p.toJson()).toList(),
                  ))
          : casoOriginal.parametrosJson,
      nomeTalhao: _trimmedOrNull(_nomeTalhaoCtrl.text),
      tamanhoHa: tamanhoHa,
      avaliacoes: casoOriginal.avaliacoes,
      avaliacoesJson: antesDepois
          ? jsonEncode(avaliacoes.map((item) => item.toJson()).toList())
          : casoOriginal.avaliacoesJson,
      roi: casoOriginal.roi,
      conclusao: _trimmedOrNull(_conclusaoCtrl.text),
      conclusaoTecnica: antesDepois && !_hasConclusao
          ? null
          : _trimmedOrNull(_conclusaoTecnicaCtrl.text),
      ativo: casoOriginal.ativo,
      status: casoOriginal.status,
      criadoEm: casoOriginal.criadoEm,
      atualizadoEm: DateTime.now().toUtc(),
      syncStatus: casoOriginal.syncStatus,
      deletadoEm: casoOriginal.deletadoEm,
    );

    final sanitizedCase = sanitizeCaseParaTipo(
      resultado ? _resultado.aplicar(updatedCase) : updatedCase,
    );
    final metalEscolhido = seletorTravado ? null : _visibilidade;
    final mesmaJanela =
        metalEscolhido != null &&
        casoOriginal.liberadoEm != null &&
        metalEscolhido == casoOriginal.visibilidade;
    final cases = (!seletorTravado && metalEscolhido != null && !mesmaJanela)
        ? (ref.read(marketingCasesProvider).valueOrNull ??
              const <MarketingCase>[])
        : const <MarketingCase>[];
    final metal = resolverMetalNaEdicao(
      editado: sanitizedCase,
      metalEscolhido: metalEscolhido,
      original: casoOriginal,
      plano: plan,
      cases: cases,
      seletorTravado: seletorTravado,
    );
    if (metal.bloqueado) {
      if (mounted) {
        _showError(_mensagemCotaMetal(metal));
        setState(() => _isSaving = false);
      }
      return;
    }

    try {
      await widget.onSalvar(metal.caso);
    } catch (_) {
      if (mounted) {
        _showError('Não foi possível salvar as alterações. Tente novamente.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String? _trimmedOrNull(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _urlOuNull(String? url) {
    final trimmed = url?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  List<String> _urlsPreenchidas(NovoCaseComparacao comparacao) {
    return [
      for (final slot in comparacao.fotos)
        if (_urlOuNull(slot.url) != null) _urlOuNull(slot.url)!,
    ];
  }

  List<AvaliacaoItem> _avaliacoesDasComparacoes(MarketingCase casoOriginal) {
    String? cultura;
    for (final item in casoOriginal.avaliacoesLivres) {
      final valor = item.cultura?.trim();
      if (valor != null && valor.isNotEmpty) {
        cultura = valor;
        break;
      }
    }
    return carimbarFotoPin([
      for (var i = 0; i < _comparacoes.length; i++)
        avaliacaoItemDaComparacao(_comparacoes[i], i, cultura),
    ], _fotoPinUrl);
  }

  bool _validateComparacoesParametros() {
    for (final comparacao in _comparacoes) {
      for (final parametro in comparacao.parametros) {
        if (parametro.titulo.trim().isEmpty) {
          _showError('Preencha o título do parâmetro comparativo.');
          return false;
        }
      }
    }
    return true;
  }

  void _addComparacao() {
    setState(
      () => _comparacoes.add(NovoCaseComparacao(id: _uuid.v4(), modo: _modo)),
    );
    HapticFeedback.lightImpact();
  }

  void _definirModo(ModoComparativoAvaliacao modo) {
    setState(() {
      _modo = modo;
      aplicarModoNasComparacoes(_comparacoes, modo);
    });
  }

  void _removeComparacao(int index) {
    if (index <= 0 || index >= _comparacoes.length) return;
    setState(() {
      _comparacoes.removeAt(index);
      _fotoPinUrl = fotoPinNasComparacoes(_fotoPinUrl, _comparacoes);
    });
    HapticFeedback.selectionClick();
  }

  void _updateComparacao(int index, NovoCaseComparacao comparacao) {
    if (index < 0 || index >= _comparacoes.length) return;
    setState(() {
      _comparacoes[index] = comparacao;
      _fotoPinUrl = fotoPinNasComparacoes(_fotoPinUrl, _comparacoes);
    });
  }

  void _addParametro(int comparacaoIndex) {
    if (comparacaoIndex < 0 || comparacaoIndex >= _comparacoes.length) return;
    final parametro = ParametroComparativo(
      id: _uuid.v4(),
      titulo: '',
      testemunha: 0,
      teste: 0,
    );
    setState(() {
      final comparacao = _comparacoes[comparacaoIndex];
      _comparacoes[comparacaoIndex] = comparacao.copyWith(
        parametros: [...comparacao.parametros, parametro],
        parametroSelecionadoId: parametro.id,
      );
    });
    HapticFeedback.lightImpact();
  }

  void _updateParametro(int comparacaoIndex, ParametroComparativo parametro) {
    if (comparacaoIndex < 0 || comparacaoIndex >= _comparacoes.length) return;
    final comparacao = _comparacoes[comparacaoIndex];
    final index = comparacao.parametros.indexWhere((p) => p.id == parametro.id);
    if (index < 0) return;
    final updated = List<ParametroComparativo>.from(comparacao.parametros);
    updated[index] = parametro;
    setState(() {
      _comparacoes[comparacaoIndex] = comparacao.copyWith(parametros: updated);
    });
  }

  void _deleteParametro(int comparacaoIndex, String id) {
    if (comparacaoIndex < 0 || comparacaoIndex >= _comparacoes.length) return;
    final comparacao = _comparacoes[comparacaoIndex];
    setState(() {
      _comparacoes[comparacaoIndex] = comparacao.copyWith(
        parametros: comparacao.parametros.where((p) => p.id != id).toList(),
        clearParametroSelecionado: comparacao.parametroSelecionadoId == id,
      );
    });
  }

  void _selectParametro(int comparacaoIndex, String? id) {
    if (comparacaoIndex < 0 || comparacaoIndex >= _comparacoes.length) return;
    setState(() {
      final comparacao = _comparacoes[comparacaoIndex];
      _comparacoes[comparacaoIndex] = comparacao.copyWith(
        parametroSelecionadoId: id,
        clearParametroSelecionado: id == null,
      );
    });
  }

  double? _parseDouble(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }

  String _mensagemCotaMetal(EdicaoMetalResultado metal) {
    final nome = (metal.metal ?? '').toUpperCase();
    final limite = metal.limite ?? 0;
    if (limite <= 0) {
      return 'Seu plano não publica cases $nome. '
          'Tire o metal para deixar o pin só no seu mapa.';
    }
    return 'Você já tem $limite cases $nome publicados. '
        'Tire o metal ou exclua um case publicado.';
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _handleClientChanged(ClientSummary? client) {
    setState(() {
      if (client == null) {
        _clientId = null;
        _selectedClientNameForFallback = null;
        return;
      }

      _clientId = client.id;
      _selectedClientNameForFallback = client.name.trim();
    });
  }

  String get _tipoLabel {
    switch (_tipo) {
      case CaseTipo.resultado:
        return 'Resultado';
      case CaseTipo.antesDepois:
      case CaseTipo.avaliacao:
        return 'Avaliação';
    }
  }

  Widget? _buildFotoSection() {
    switch (_tipo) {
      case CaseTipo.resultado:
        return null;
      case CaseTipo.antesDepois:
        return NovoCaseAntesDepoisSection(
          comparacoes: _comparacoes,
          modo: _modo,
          onModoChanged: _definirModo,
          produtoUtilizado: _produtoCtrl.text,
          hasConclusao: _hasConclusao,
          conclusaoCtrl: _conclusaoTecnicaCtrl,
          onAddComparacao: _addComparacao,
          onRemoveComparacao: _removeComparacao,
          onComparacaoChanged: _updateComparacao,
          onAddParametro: _addParametro,
          onParametroChanged: _updateParametro,
          onDeleteParametro: _deleteParametro,
          onSelectParametro: _selectParametro,
          onAddConclusao: () => setState(() => _hasConclusao = true),
          fotoPinUrl: _fotoPinUrl,
          onFotoPinEscolhida: (url) => setState(() => _fotoPinUrl = url),
          onRemoveConclusao: () => setState(() {
            _hasConclusao = false;
            _conclusaoTecnicaCtrl.clear();
          }),
        );
      case CaseTipo.avaliacao:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan =
        ref.watch(planoAtivoProvider).valueOrNull ?? UserPlan.free(userId: '');
    final enabledMetals = MarketingVisibilityPolicy.metaisSelecionaveis(plan);
    final seletorTravado = MarketingVisibilityPolicy.seletorTotalmenteTravado(
      plan,
    );
    final PlanoMarketing? selectedVisibilidadeUi = seletorTravado
        ? null
        : _visibilidade;

    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    // Modal já pinta prata iOS — evitar segundo painel opaco (“dois sheets”).
    final sheetBg = v.sheetBackground;
    final sheetRadius = v.sheetRadius;
    final handleColor = v.handleColor;
    final titleColor = v.titleColor;
    final hintColor = v.subtitleColor;
    final lockAccent = isIos ? v.iconStroke : context.themeAccent;
    final dropdownBg = v.cardBackground;
    final fieldText = v.titleColor;
    final fotoSection = _buildFotoSection();
    final resultado = _tipo == CaseTipo.resultado;

    return SafeArea(
      top: false,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(sheetRadius),
            ),
            border: isIos
                ? Border(top: BorderSide(color: v.sheetBorder))
                : null,
          ),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              20 + kFabSafeArea + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: handleColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Editar case',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: titleColor,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      IconButton(
                        onPressed: widget.onClose,
                        icon: Icon(Icons.close, color: titleColor),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  novoCaseSectionLabel('Tipo do case'),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: lockAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: lockAccent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: lockAccent.withValues(alpha: 0.9),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _tipoLabel,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: titleColor,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  novoCaseSectionLabel('Visibilidade'),
                  const SizedBox(height: 10),
                  PlanoMarketingSelector(
                    selectedPlano: selectedVisibilidadeUi,
                    enabledMetals: enabledMetals,
                    onChanged: (value) => setState(() => _visibilidade = value),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    seletorTravado
                        ? 'Disponível com plano pago. O pin fica só no seu mapa.'
                        : 'Sem metal, o pin fica só no seu mapa. '
                              'Toque em Bronze, Prata ou Ouro quando quiser que outras pessoas vejam.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: v.subtitleColor),
                  ),
                  const SizedBox(height: 20),
                  if (resultado && widget.caso.drawingId != null) ...[
                    novoCaseSectionLabel('Campo de teste'),
                    const SizedBox(height: 8),
                    Text(
                      '${_nomeTalhaoCtrl.text.trim().isEmpty ? 'Teste' : _nomeTalhaoCtrl.text.trim()}'
                      ' · ${_tamanhoHaCtrl.text.trim()} ha',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: titleColor),
                    ),
                    const SizedBox(height: 20),
                  ],
                  novoCaseSectionLabel(
                    resultado ? 'Identificação' : 'Dados principais',
                  ),
                  const SizedBox(height: 10),
                  MarketingClientSelector(
                    selectedClientId: _clientId,
                    onChanged: _handleClientChanged,
                  ),
                  const SizedBox(height: 8),
                  novoCaseFieldBox(
                    child: Column(
                      children: [
                        novoCaseTextInput(
                          _produtorCtrl,
                          'Produtor',
                          required: marketingProdutorFieldRequired(
                            clientId: _clientId,
                          ),
                        ),
                        const NovoCaseFDivider(),
                        novoCaseTextInput(_fazendaCtrl, 'Fazenda'),
                        const NovoCaseFDivider(),
                        novoCaseTextInput(
                          _produtoCtrl,
                          'Produto utilizado',
                          required: true,
                        ),
                        if (!resultado) ...[
                          const NovoCaseFDivider(),
                          novoCaseTextInput(
                            _localizacaoCtrl,
                            'Localização (ex: Jataizinho - PR)',
                            required: true,
                          ),
                        ],
                        if (resultado) ...[
                          const NovoCaseFDivider(),
                          _resultado.campoLocalizacao(),
                        ],
                      ],
                    ),
                  ),
                  if (resultado) ...[
                    EditCaseResultadoFields(
                      form: _resultado,
                      fotos: _fotosResultado,
                      onFotosChanged: (urls) =>
                          setState(() => _fotosResultado = urls),
                      onChanged: () => setState(() {}),
                      nomeVendedorCtrl: _nomeVendedorCtrl,
                      telefoneCtrl: _telefoneCtrl,
                    ),
                  ] else ...[
                    const SizedBox(height: 20),
                    novoCaseSectionLabel('Produtividade (opcional)'),
                    const SizedBox(height: 10),
                    novoCaseFieldBox(
                      child: Column(
                        children: [
                          novoCaseTextInput(
                            _produtividadeCtrl,
                            'Valor',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                          ),
                          const NovoCaseFDivider(),
                          DropdownButtonFormField<ProdutividadeUnidade>(
                            initialValue: _produtividadeUnidade,
                            dropdownColor: dropdownBg,
                            iconEnabledColor: fieldText,
                            style: TextStyle(color: fieldText),
                            decoration: const InputDecoration(
                              // O tema global pinta o campo de branco; o card do
                              // novoCaseFieldBox já traz o fundo do sheet.
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              errorBorder: InputBorder.none,
                              focusedErrorBorder: InputBorder.none,
                              disabledBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              isDense: true,
                            ),
                            hint: Text(
                              'Unidade da produtividade',
                              style: TextStyle(color: hintColor),
                            ),
                            items: ProdutividadeUnidade.values
                                .map(
                                  (unit) => DropdownMenuItem(
                                    value: unit,
                                    child: Text(
                                      unit.toValue(),
                                      style: TextStyle(color: fieldText),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) =>
                                setState(() => _produtividadeUnidade = value),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    novoCaseSectionLabel('Talhão'),
                    const SizedBox(height: 10),
                    novoCaseFieldBox(
                      child: Column(
                        children: [
                          novoCaseTextInput(
                            _nomeTalhaoCtrl,
                            'Nome do talhão',
                            required: _tipo == CaseTipo.avaliacao,
                          ),
                          const NovoCaseFDivider(),
                          novoCaseTextInput(
                            _tamanhoHaCtrl,
                            'Tamanho (ha)',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (fotoSection != null) ...[
                      const SizedBox(height: 20),
                      fotoSection,
                    ],
                    if (_tipo != CaseTipo.antesDepois ||
                        _conclusaoCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 20),
                      novoCaseSectionLabel('Conclusão'),
                      const SizedBox(height: 10),
                      novoCaseFieldBox(
                        child: Column(
                          children: [
                            novoCaseTextInput(
                              _conclusaoCtrl,
                              'Conclusão',
                              maxLines: 3,
                            ),
                            // Antes/Depois edita a conclusão técnica no bloco da
                            // própria seção; aqui seria o mesmo campo duplicado.
                            if (_tipo != CaseTipo.antesDepois) ...[
                              const NovoCaseFDivider(),
                              novoCaseTextInput(
                                _conclusaoTecnicaCtrl,
                                'Conclusão técnica',
                                maxLines: 4,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    novoCaseSectionLabel('Vendedor (opcional)'),
                    const SizedBox(height: 8),
                    novoCaseFieldBox(
                      child: Column(
                        children: [
                          novoCaseTextInput(
                            _nomeVendedorCtrl,
                            'Nome do Vendedor',
                          ),
                          const NovoCaseFDivider(),
                          novoCaseTextInput(
                            _telefoneCtrl,
                            'Telefone',
                            keyboardType: TextInputType.phone,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  SheetActionButton(
                    label: _isSaving ? 'Salvando...' : 'Salvar',
                    onPressed: _isSaving ? null : _handleSalvar,
                  ),
                  const SizedBox(height: 8),
                  SheetActionButton(
                    label: 'Cancelar',
                    role: SheetActionRole.secondary,
                    onPressed: _isSaving ? null : widget.onClose,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
