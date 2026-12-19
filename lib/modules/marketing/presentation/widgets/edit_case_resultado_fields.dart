import 'package:flutter/material.dart';

import '../../../../core/design/sf_icons.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/produtividade_unidade.dart';
import '../../domain/story_linhas_publicacao.dart';
import 'novo_case_data_picker.dart';
import 'novo_case_form_helpers.dart';
import 'novo_case_resultado_section.dart';

/// Estado dos campos do Resultado na edição — os mesmos da criação no mapa.
class EditCaseResultadoForm {
  final MarketingCase caso;
  final localizacaoCtrl = TextEditingController();
  final descricaoCtrl = TextEditingController();
  final prodSemProdutoCtrl = TextEditingController();
  final prodComProdutoCtrl = TextEditingController();
  final custoProdutoPorHaCtrl = TextEditingController();
  final valorGraoCtrl = TextEditingController();
  DateTime? dataCase;
  ProdutividadeUnidade unidade = ProdutividadeUnidade.scHa;
  bool unidadeAlterada = false;
  StoryLinhasPublicacao storyLinhas = StoryLinhasPublicacao.todas;

  EditCaseResultadoForm(this.caso) {
    localizacaoCtrl.text = caso.localizacaoTexto;
    descricaoCtrl.text = caso.descricao ?? '';
    dataCase = caso.dataCase;
    prodSemProdutoCtrl.text = _texto(caso.prodSemProduto);
    prodComProdutoCtrl.text = _texto(caso.prodComProduto);
    custoProdutoPorHaCtrl.text = _texto(caso.custoProdutoPorHa);
    valorGraoCtrl.text = _texto(caso.valorGrao);
    for (final item in ProdutividadeUnidade.values) {
      if (item.toValue() == caso.unidadeProdutividade) unidade = item;
    }
    storyLinhas = caso.storyLinhas;
  }

  List<TextEditingController> get _roiCtrls => [
    prodSemProdutoCtrl,
    prodComProdutoCtrl,
    custoProdutoPorHaCtrl,
    valorGraoCtrl,
  ];

  /// Case que já tem ROI completo não pode perdê-lo na edição. Case antigo
  /// sem ROI pode continuar com os campos vazios.
  bool get roiObrigatorio => caso.computeRoi() != null;

  bool get roiValido => _roiCtrls.every((ctrl) {
    if (!roiObrigatorio && ctrl.text.trim().isEmpty) return true;
    final valor = _numero(ctrl);
    return valor != null && valor > 0;
  });

  Widget campoLocalizacao() => novoCaseCampoLinha(
    icon: SFIcons.location,
    controller: localizacaoCtrl,
    label: 'Localização',
    exemplo: 'Ex.: Jataizinho - PR',
    required: caso.localizacaoTexto.trim().isNotEmpty,
    textCapitalization: TextCapitalization.words,
  );

  /// Devolve [base] com o que foi editado nos campos do Resultado.
  MarketingCase aplicar(MarketingCase base) {
    final descricao = descricaoCtrl.text.trim();
    final gravaUnidade =
        unidadeAlterada ||
        (caso.unidadeProdutividade == null &&
            _roiCtrls.any((c) => c.text.trim().isNotEmpty));
    // Mapa em vez de copyWith: copyWith não consegue limpar um campo.
    return MarketingCase.fromJson({
      ...base.toJson(),
      'user_id': base.ownerUserId,
      'avaliacoes': base.avaliacoes.map((item) => item.toJson()).toList(),
      'localizacao_texto': localizacaoCtrl.text.trim(),
      'data_case': dataCase?.toIso8601String(),
      'descricao': descricao.isEmpty ? null : descricao,
      'prod_sem_produto': _numero(prodSemProdutoCtrl),
      'prod_com_produto': _numero(prodComProdutoCtrl),
      'unidade_produtividade': gravaUnidade
          ? unidade.toValue()
          : caso.unidadeProdutividade,
      'custo_produto_por_ha': _numero(custoProdutoPorHaCtrl),
      'valor_grao': _numero(valorGraoCtrl),
      'story_linhas_json': storyLinhas.toJsonString(),
    });
  }

  void dispose() {
    localizacaoCtrl.dispose();
    descricaoCtrl.dispose();
    for (final ctrl in _roiCtrls) {
      ctrl.dispose();
    }
  }

  static double? _numero(TextEditingController ctrl) =>
      double.tryParse(ctrl.text.trim().replaceAll(',', '.'));

  static String _texto(double? valor) {
    if (valor == null) return '';
    final texto = valor == valor.roundToDouble()
        ? valor.toStringAsFixed(0)
        : valor.toString();
    return texto.replaceAll('.', ',');
  }
}

/// Data, produtividade, ROI, fotos, vendedor e descrição — ordem da criação.
class EditCaseResultadoFields extends StatelessWidget {
  final EditCaseResultadoForm form;
  final List<String> fotos;
  final ValueChanged<List<String>> onFotosChanged;
  final VoidCallback onChanged;
  final TextEditingController nomeVendedorCtrl;
  final TextEditingController telefoneCtrl;

  const EditCaseResultadoFields({
    super.key,
    required this.form,
    required this.fotos,
    required this.onFotosChanged,
    required this.onChanged,
    required this.nomeVendedorCtrl,
    required this.telefoneCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        novoCaseSectionLabel('Data do Case'),
        const SizedBox(height: 8),
        NovoCaseDataPicker(
          data: form.dataCase,
          onChanged: (data) {
            form.dataCase = data;
            onChanged();
          },
        ),
        const SizedBox(height: 14),
        NovoCaseResultadoSection(
          fotosResultado: fotos,
          onFotosChanged: onFotosChanged,
          prodSemProdutoCtrl: form.prodSemProdutoCtrl,
          prodComProdutoCtrl: form.prodComProdutoCtrl,
          custoProdutoPorHaCtrl: form.custoProdutoPorHaCtrl,
          valorGraoCtrl: form.valorGraoCtrl,
          unidade: form.unidade,
          tamanhoHa: form.caso.tamanhoHa,
          areaTotal: null,
          onUnidadeChanged: (unidade) {
            form.unidade = unidade;
            form.unidadeAlterada = true;
            onChanged();
          },
          onRoiChanged: onChanged,
          storyLinhas: form.storyLinhas,
          onStoryLinhasChanged: (linhas) {
            form.storyLinhas = linhas;
            onChanged();
          },
          obrigatorio: form.roiObrigatorio,
          rotulosFixos: true,
        ),
        novoCaseSectionLabel('Vendedor (opcional)'),
        const SizedBox(height: 8),
        novoCaseFieldBox(
          child: Column(
            children: [
              novoCaseTextInput(nomeVendedorCtrl, 'Nome do Vendedor'),
              const NovoCaseFDivider(),
              novoCaseTextInput(
                telefoneCtrl,
                'Telefone',
                keyboardType: TextInputType.phone,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        novoCaseFieldBox(
          child: novoCaseTextInput(
            form.descricaoCtrl,
            'Descrição (opcional)',
            maxLines: 3,
          ),
        ),
      ],
    );
  }
}
