import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/design/sf_icons.dart';
import 'marketing_produtor_field.dart';
import 'novo_case_form_helpers.dart';

/// Fazenda, produto e localização; talhão, área e cultura abrem quando a
/// pessoa pede ou quando já chegam preenchidos (visita, campo de teste).
class NovoCaseIdentificacaoCampos extends StatefulWidget {
  const NovoCaseIdentificacaoCampos({
    super.key,
    required this.clientId,
    required this.comTalhao,
    required this.fazendaCtrl,
    required this.produtoCtrl,
    required this.localizacaoCtrl,
    required this.talhaoCtrl,
    required this.areaCtrl,
    required this.culturaCtrl,
  });

  final String? clientId;

  /// A Avaliação aceita talhão, área e cultura; o Resultado não.
  final bool comTalhao;
  final TextEditingController fazendaCtrl;
  final TextEditingController produtoCtrl;
  final TextEditingController localizacaoCtrl;
  final TextEditingController talhaoCtrl;
  final TextEditingController areaCtrl;
  final TextEditingController culturaCtrl;

  @override
  State<NovoCaseIdentificacaoCampos> createState() =>
      _NovoCaseIdentificacaoCamposState();
}

class _NovoCaseIdentificacaoCamposState
    extends State<NovoCaseIdentificacaoCampos> {
  bool _talhaoAberto = false;

  @override
  void initState() {
    super.initState();
    _abrirSePreenchido();
  }

  @override
  void didUpdateWidget(covariant NovoCaseIdentificacaoCampos oldWidget) {
    super.didUpdateWidget(oldWidget);
    _abrirSePreenchido();
  }

  /// Só abre: apagar o texto não fecha os campos na mão de quem digita.
  void _abrirSePreenchido() {
    _talhaoAberto =
        _talhaoAberto ||
        [
          widget.talhaoCtrl,
          widget.areaCtrl,
          widget.culturaCtrl,
        ].any((ctrl) => ctrl.text.trim().isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        novoCaseFieldBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              novoCaseCampoLinha(
                icon: CupertinoIcons.house,
                controller: widget.fazendaCtrl,
                label: 'Fazenda',
                exemplo: 'Nome da fazenda',
                textCapitalization: TextCapitalization.words,
              ),
              MarketingFazendaSugestoes(
                clientId: widget.clientId,
                controller: widget.fazendaCtrl,
              ),
              const NovoCaseFDivider(),
              novoCaseCampoLinha(
                icon: SFIcons.science,
                controller: widget.produtoCtrl,
                label: 'Produto utilizado *',
                exemplo: 'Nome do produto',
                required: true,
              ),
              const NovoCaseFDivider(),
              novoCaseCampoLinha(
                icon: SFIcons.location,
                controller: widget.localizacaoCtrl,
                label: 'Localização *',
                exemplo: 'Ex.: Jataizinho - PR',
                required: true,
                textCapitalization: TextCapitalization.words,
              ),
              if (widget.comTalhao && _talhaoAberto) ...[
                const NovoCaseFDivider(),
                novoCaseCampoLinha(
                  icon: SFIcons.mapOutlined,
                  controller: widget.talhaoCtrl,
                  label: 'Talhão',
                  exemplo: 'Nome do talhão',
                ),
                const NovoCaseFDivider(),
                novoCaseCampoLinha(
                  icon: CupertinoIcons.crop,
                  controller: widget.areaCtrl,
                  label: 'Área (ha)',
                  exemplo: 'Ex.: 42,5',
                  keyboardType: TextInputType.number,
                ),
                const NovoCaseFDivider(),
                novoCaseCampoLinha(
                  icon: SFIcons.leaf,
                  controller: widget.culturaCtrl,
                  label: 'Cultura',
                  exemplo: 'Ex.: Soja',
                ),
              ],
            ],
          ),
        ),
        if (widget.comTalhao && !_talhaoAberto) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              setState(() => _talhaoAberto = true);
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Adicionar talhão, área e cultura'),
            style: novoCaseGhostOutlinedButtonStyle(context),
          ),
        ],
      ],
    );
  }
}
