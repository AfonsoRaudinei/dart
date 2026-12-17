import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:soloforte_app/core/permissions/location_permission_gate.dart';
import 'package:soloforte_app/core/ui/sheets/sheet_close_button.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../domain/entities/avaliacao_item.dart';
import '../../domain/marketing_pin_foto.dart';
import '../models/novo_case_comparacao.dart';
import '../../domain/entities/parametro_comparativo.dart';
import 'comparativo_chart.dart';
import 'conclusao_bloco_widget.dart';
import 'foto_picker_widget.dart';
import 'novo_case_data_picker.dart';
import 'novo_case_form_helpers.dart';
import 'parametro_card.dart';

/// Seção unificada Antes/Depois: N comparações (fotos + parâmetros), conclusão opcional.
class NovoCaseAntesDepoisSection extends StatelessWidget {
  final List<NovoCaseComparacao> comparacoes;
  final String produtoUtilizado;
  final bool hasConclusao;
  final TextEditingController conclusaoCtrl;
  final VoidCallback onAddComparacao;
  final ValueChanged<int> onRemoveComparacao;
  final void Function(int index, NovoCaseComparacao comparacao)
  onComparacaoChanged;
  final ValueChanged<int> onAddParametro;
  final void Function(int comparacaoIndex, ParametroComparativo parametro)
  onParametroChanged;
  final void Function(int comparacaoIndex, String parametroId)
  onDeleteParametro;
  final void Function(int comparacaoIndex, String? parametroId)
  onSelectParametro;
  final VoidCallback onAddConclusao;
  final VoidCallback onRemoveConclusao;
  final ModoComparativoAvaliacao modo;
  final ValueChanged<ModoComparativoAvaliacao> onModoChanged;

  /// Escolha explícita da foto do pin. Null = ainda não escolheu.
  final String? fotoPinUrl;
  final ValueChanged<String>? onFotoPinEscolhida;

  const NovoCaseAntesDepoisSection({
    super.key,
    required this.comparacoes,
    required this.produtoUtilizado,
    required this.hasConclusao,
    required this.conclusaoCtrl,
    required this.onAddComparacao,
    required this.onRemoveComparacao,
    required this.onComparacaoChanged,
    required this.onAddParametro,
    required this.onParametroChanged,
    required this.onDeleteParametro,
    required this.onSelectParametro,
    required this.onAddConclusao,
    required this.onRemoveConclusao,
    required this.modo,
    required this.onModoChanged,
    this.fotoPinUrl,
    this.onFotoPinEscolhida,
  });

  @override
  Widget build(BuildContext context) {
    final todas = _urlsPreenchidas(comparacoes);
    final primeira = comparacoes.isEmpty
        ? const <String>[]
        : _urlsDoBloco(comparacoes.first);
    final pinEfetiva = resolverFotoPinAvaliacao(
      escolhida: fotoPinUrl,
      fotosPrimeiraPreenchidas: primeira,
      todas: todas,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        novoCaseSectionLabel('Comparativo'),
        const SizedBox(height: 8),
        _ModoComparativoChips(modo: modo, onChanged: onModoChanged),
        const SizedBox(height: 14),
        ...List.generate(comparacoes.length, (index) {
          final comparacao = comparacoes[index];
          final titulo = 'Comparação ${index + 1}';
          return Padding(
            padding: EdgeInsets.only(
              bottom: index < comparacoes.length - 1 ? 8 : 0,
            ),
            child: _ComparacaoBloco(
              key: ValueKey(comparacao.id),
              titulo: titulo,
              showRemove: index > 0,
              showDataComparacao: index > 0,
              comparacao: comparacao,
              onRemove: () => onRemoveComparacao(index),
              modo: modo,
              onChanged: (updated) => onComparacaoChanged(index, updated),
              parametros: comparacao.parametros,
              parametroSelecionadoId: comparacao.parametroSelecionadoId,
              onAddParametroForBloco: () => onAddParametro(index),
              onSelectParametro: (id) => onSelectParametro(index, id),
              onParametroChanged: (p) => onParametroChanged(index, p),
              onDeleteParametro: (id) => onDeleteParametro(index, id),
              fotoPinEfetiva: pinEfetiva,
              totalFotos: todas.length,
              onFotoPinEscolhida: onFotoPinEscolhida,
            ),
          );
        }),
        OutlinedButton.icon(
          onPressed: onAddComparacao,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Adicionar comparação'),
          style: novoCaseGhostOutlinedButtonStyle(context),
        ),
        const SizedBox(height: 10),
        if (!hasConclusao)
          OutlinedButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              onAddConclusao();
            },
            icon: const Icon(Icons.notes_rounded),
            label: const Text('Adicionar Conclusão Técnica'),
            style: novoCaseGhostOutlinedButtonStyle(context),
          )
        else
          ConclusaoBlocoWidget(
            conclusaoCtrl: conclusaoCtrl,
            onRemove: onRemoveConclusao,
          ),
        const SizedBox(height: 14),
      ],
    );
  }
}

class _ComparacaoBloco extends StatefulWidget {
  final String titulo;
  final bool showRemove;
  final bool showDataComparacao;
  final NovoCaseComparacao comparacao;
  final ModoComparativoAvaliacao modo;
  final VoidCallback onRemove;
  final ValueChanged<NovoCaseComparacao> onChanged;
  final List<ParametroComparativo> parametros;
  final String? parametroSelecionadoId;
  final VoidCallback onAddParametroForBloco;
  final ValueChanged<String?> onSelectParametro;
  final ValueChanged<ParametroComparativo> onParametroChanged;
  final ValueChanged<String> onDeleteParametro;
  final String? fotoPinEfetiva;
  final int totalFotos;
  final ValueChanged<String>? onFotoPinEscolhida;

  const _ComparacaoBloco({
    super.key,
    required this.titulo,
    required this.showRemove,
    required this.showDataComparacao,
    required this.comparacao,
    required this.modo,
    required this.onRemove,
    required this.onChanged,
    required this.parametros,
    required this.parametroSelecionadoId,
    required this.onAddParametroForBloco,
    required this.onSelectParametro,
    required this.onParametroChanged,
    required this.onDeleteParametro,
    required this.fotoPinEfetiva,
    required this.totalFotos,
    required this.onFotoPinEscolhida,
  });

  @override
  State<_ComparacaoBloco> createState() => _ComparacaoBlocoState();
}

class _ComparacaoBlocoState extends State<_ComparacaoBloco> {
  final Map<String, TextEditingController> _rotulos = {};
  late final TextEditingController _textoCtrl;
  bool _capturandoLocal = false;
  String? _erroLocal;

  @override
  void initState() {
    super.initState();
    _textoCtrl = TextEditingController(text: widget.comparacao.texto);
    for (final slot in widget.comparacao.fotos) {
      _rotulos[slot.id] = TextEditingController(text: slot.rotulo);
    }
  }

  @override
  void didUpdateWidget(covariant _ComparacaoBloco oldWidget) {
    super.didUpdateWidget(oldWidget);
    _dropUnusedRotulos();
    for (final slot in widget.comparacao.fotos) {
      final controller = _rotulos[slot.id];
      if (controller == null) {
        _rotulos[slot.id] = TextEditingController(text: slot.rotulo);
      } else {
        _align(controller, slot.rotulo);
      }
    }
    _align(_textoCtrl, widget.comparacao.texto);
  }

  @override
  void dispose() {
    for (final controller in _rotulos.values) {
      controller.dispose();
    }
    _textoCtrl.dispose();
    super.dispose();
  }

  void _dropUnusedRotulos() {
    final vivos = widget.comparacao.fotos.map((slot) => slot.id).toSet();
    final mortos = _rotulos.keys.where((id) => !vivos.contains(id)).toList();
    for (final id in mortos) {
      final controller = _rotulos.remove(id);
      if (controller == null) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.dispose();
      });
    }
  }

  void _align(TextEditingController controller, String value) {
    if (controller.text == value) return;
    // O modo troca o rótulo enquanto o bloco ainda está sendo montado.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || controller.text == value) return;
      controller.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    });
  }

  void _setRotulo(int index, String rotulo) {
    final fotos = [
      for (var i = 0; i < widget.comparacao.fotos.length; i++)
        if (i == index)
          widget.comparacao.fotos[i].copyWith(rotulo: rotulo)
        else
          widget.comparacao.fotos[i],
    ];
    widget.onChanged(widget.comparacao.copyWith(fotos: fotos));
  }

  void _setUrl(int index, String? url) {
    final fotos = [
      for (var i = 0; i < widget.comparacao.fotos.length; i++)
        if (i == index)
          widget.comparacao.fotos[i].copyWith(url: url, clearUrl: url == null)
        else
          widget.comparacao.fotos[i],
    ];
    widget.onChanged(widget.comparacao.copyWith(fotos: fotos));
  }

  void _addFoto() {
    final fotos = widget.comparacao.fotos;
    if (fotos.length >= 3) return;
    final rotulo = fotos.length == 1
        ? rotuloPadraoComparativo(widget.modo, 1)
        : '';
    HapticFeedback.selectionClick();
    widget.onChanged(
      widget.comparacao.copyWith(
        fotos: [
          ...fotos,
          NovoCaseFotoSlot(rotulo: rotulo),
        ],
      ),
    );
  }

  void _removeFoto(int index) {
    final fotos = widget.comparacao.fotos;
    if (fotos.length <= 1 || index < 0 || index >= fotos.length) return;
    HapticFeedback.selectionClick();
    widget.onChanged(
      widget.comparacao.copyWith(
        fotos: [
          for (var i = 0; i < fotos.length; i++)
            if (i != index) fotos[i],
        ],
      ),
    );
  }

  Future<void> _usarLocalizacaoAtual() async {
    if (_capturandoLocal) return;
    setState(() {
      _capturandoLocal = true;
      _erroLocal = null;
    });
    try {
      final ligada = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return;
      if (!ligada) {
        setState(() {
          _capturandoLocal = false;
          _erroLocal = 'Não achamos sua posição. Confira se o GPS está ligado.';
        });
        return;
      }
      var permissao = await Geolocator.checkPermission();
      if (!mounted) return;
      if (permissao == LocationPermission.denied) {
        permissao = await LocationPermissionGate.request();
        if (!mounted) return;
      }
      if (permissao == LocationPermission.denied ||
          permissao == LocationPermission.deniedForever) {
        setState(() {
          _capturandoLocal = false;
          _erroLocal = 'Não achamos sua posição. Confira se o GPS está ligado.';
        });
        return;
      }
      final posicao = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;
      widget.onChanged(
        widget.comparacao.copyWith(
          latitude: posicao.latitude,
          longitude: posicao.longitude,
        ),
      );
      setState(() => _capturandoLocal = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _capturandoLocal = false;
        _erroLocal = 'Não achamos sua posição. Confira se o GPS está ligado.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final comparacao = widget.comparacao;
    final v = SoloForteSheetVisuals.of(context);
    final localRegistrado =
        comparacao.latitude != null && comparacao.longitude != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.titulo,
                style: TextStyle(
                  color: novoCasePrimaryTextColor(context),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            if (widget.showRemove)
              IconButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  widget.onRemove();
                },
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Remover comparação',
              ),
          ],
        ),
        if (widget.showDataComparacao) ...[
          const SizedBox(height: 8),
          Text(
            'Data desta comparação',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12,
              color: novoCaseSecondaryTextColor(context),
            ),
          ),
          const SizedBox(height: 6),
          NovoCaseDataPicker(
            data: comparacao.dataComparacao,
            onChanged: (data) {
              widget.onChanged(comparacao.copyWith(dataComparacao: data));
            },
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _capturandoLocal ? null : _usarLocalizacaoAtual,
          icon: const Icon(Icons.my_location_outlined),
          label: Text(
            _capturandoLocal ? 'Buscando posição...' : 'Usar localização atual',
          ),
          style: novoCaseGhostOutlinedButtonStyle(context),
        ),
        if (localRegistrado) ...[
          const SizedBox(height: 6),
          Text(
            'Localização registrada.',
            style: TextStyle(fontSize: 12, color: v.subtitleColor),
          ),
        ],
        if (_erroLocal != null) ...[
          const SizedBox(height: 6),
          Text(
            _erroLocal!,
            style: TextStyle(fontSize: 12, color: v.subtitleColor),
          ),
        ],
        const SizedBox(height: 8),
        ...widget.parametros.map(
          (parametro) => ParametroCard(
            key: ValueKey('${comparacao.id}-${parametro.id}'),
            parametro: parametro,
            selected: widget.parametroSelecionadoId == parametro.id,
            onChanged: widget.onParametroChanged,
            onDelete: () => widget.onDeleteParametro(parametro.id),
            onTap: () => widget.onSelectParametro(
              widget.parametroSelecionadoId == parametro.id
                  ? null
                  : parametro.id,
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: widget.onAddParametroForBloco,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Adicionar Parâmetro'),
          style: novoCaseGhostOutlinedButtonStyle(context),
        ),
        const SizedBox(height: 12),
        ComparativoChart(
          parametros: widget.parametros,
          selecionadoId: widget.parametroSelecionadoId,
          onSelect: widget.onSelectParametro,
        ),
        const SizedBox(height: 12),
        novoCaseSectionLabel('Fotos'),
        const SizedBox(height: 8),
        _gradeFotos(context),
        if (widget.totalFotos == 1 && _blocoTemFoto) ...[
          const SizedBox(height: 6),
          Text(
            'Esta foto fica no pin.',
            style: TextStyle(
              fontSize: 12,
              color: SoloForteSheetVisuals.of(context).subtitleColor,
            ),
          ),
        ],
        if (comparacao.fotos.length < 3) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _addFoto,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Adicionar foto'),
            style: novoCaseGhostOutlinedButtonStyle(context),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Texto',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 12,
            color: novoCaseSecondaryTextColor(context),
          ),
        ),
        const SizedBox(height: 6),
        novoCaseFieldBox(
          child: novoCaseTextInput(
            _textoCtrl,
            'Nota livre (opcional)',
            maxLines: 3,
            onChanged: (value) {
              widget.onChanged(comparacao.copyWith(texto: value));
            },
          ),
        ),
      ],
    );
  }

  Widget _gradeFotos(BuildContext context) {
    final n = widget.comparacao.fotos.length;
    if (n <= 1) return _slot(context, 0);
    if (n == 2) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _slot(context, 0)),
          const SizedBox(width: 12),
          Expanded(child: _slot(context, 1)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _slot(context, 0)),
            const SizedBox(width: 12),
            Expanded(child: _slot(context, 1)),
          ],
        ),
        const SizedBox(height: 12),
        _slot(context, 2),
      ],
    );
  }

  Widget _slot(BuildContext context, int index) {
    final slot = widget.comparacao.fotos[index];
    final controller = _rotulos[slot.id];
    final canRemove = widget.comparacao.fotos.length > 1;
    final url = _urlLimpa(slot.url);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: controller == null
                  ? const SizedBox.shrink()
                  : novoCaseFieldBox(
                      child: novoCaseTextInput(
                        controller,
                        'Rótulo',
                        onChanged: (value) => _setRotulo(index, value),
                      ),
                    ),
            ),
            if (canRemove)
              SheetCloseButton(
                onPressed: () => _removeFoto(index),
                tooltip: 'Remover foto',
                size: 24,
              ),
          ],
        ),
        const SizedBox(height: 6),
        FotoPickerWidget(
          label: 'Foto',
          url: slot.url,
          folder: 'antes_depois',
          height: 96,
          required: false,
          includeVegetalInversion: true,
          onChanged: (url) => _setUrl(index, url),
        ),
        if (widget.totalFotos >= 2 && url != null) ...[
          const SizedBox(height: 6),
          _capsulaPin(context, slot, url),
        ],
      ],
    );
  }

  bool get _blocoTemFoto =>
      widget.comparacao.fotos.any((slot) => _urlLimpa(slot.url) != null);

  Widget _capsulaPin(BuildContext context, NovoCaseFotoSlot slot, String url) {
    final v = SoloForteSheetVisuals.of(context);
    final selecionada = widget.fotoPinEfetiva == url;
    final escolher = widget.onFotoPinEscolhida;
    return Align(
      alignment: Alignment.center,
      child: GestureDetector(
        key: ValueKey(
          selecionada
              ? 'foto-pin-selecionada-${slot.id}'
              : 'foto-pin-${slot.id}',
        ),
        onTap: selecionada || escolher == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                escolher(url);
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: selecionada ? v.ctaBackground : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selecionada ? v.ctaBackground : v.cardBorder,
            ),
          ),
          child: Text(
            selecionada ? 'No mapa' : 'Usar no mapa',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selecionada ? v.ctaText : v.subtitleColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _ModoComparativoChips extends StatelessWidget {
  final ModoComparativoAvaliacao modo;
  final ValueChanged<ModoComparativoAvaliacao> onChanged;

  const _ModoComparativoChips({required this.modo, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _chip(
            context,
            label: 'Antes e depois',
            selected: modo == ModoComparativoAvaliacao.antesDepois,
            onTap: () => onChanged(ModoComparativoAvaliacao.antesDepois),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _chip(
            context,
            label: 'No mesmo dia',
            selected: modo == ModoComparativoAvaliacao.mesmoDia,
            onTap: () => onChanged(ModoComparativoAvaliacao.mesmoDia),
          ),
        ),
      ],
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final v = SoloForteSheetVisuals.of(context);
    return GestureDetector(
      onTap: () {
        if (selected) return;
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? v.ctaBackground : Colors.transparent,
          borderRadius: BorderRadius.circular(v.ctaRadius),
          border: Border.all(color: selected ? v.ctaBackground : v.cardBorder),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: selected ? v.ctaText : v.subtitleColor,
            fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

List<String> _urlsPreenchidas(List<NovoCaseComparacao> comparacoes) {
  return [for (final comparacao in comparacoes) ..._urlsDoBloco(comparacao)];
}

List<String> _urlsDoBloco(NovoCaseComparacao comparacao) {
  return [
    for (final slot in comparacao.fotos)
      if (_urlLimpa(slot.url) case final url?) url,
  ];
}

String? _urlLimpa(String? raw) {
  final url = raw?.trim();
  if (url == null || url.isEmpty) return null;
  return url;
}

/// Item da comparação, ainda sem a foto do pin. O save carimba depois.
AvaliacaoItem avaliacaoItemDaComparacao(
  NovoCaseComparacao comparacao,
  int index,
  String? cultura,
) {
  final fotos = comparacao.fotos;
  final texto = comparacao.texto.trim();
  final culturaLimpa = cultura?.trim();
  return AvaliacaoItem(
    id: comparacao.id,
    titulo: 'Comparação ${index + 1}',
    nomeLadoA: fotos.isNotEmpty ? fotos[0].rotulo.trim() : '',
    nomeLadoB: fotos.length > 1 ? fotos[1].rotulo.trim() : '',
    nomeLadoC: fotos.length > 2 ? fotos[2].rotulo.trim() : null,
    fotoLadoAPath: fotos.isNotEmpty ? _urlLimpa(fotos[0].url) : null,
    fotoLadoBPath: fotos.length > 1 ? _urlLimpa(fotos[1].url) : null,
    fotoLadoCPath: fotos.length > 2 ? _urlLimpa(fotos[2].url) : null,
    cultura: culturaLimpa == null || culturaLimpa.isEmpty ? null : culturaLimpa,
    parametros: comparacao.parametros,
    observacoes: texto.isEmpty ? null : texto,
    dataComparacao: comparacao.dataComparacao,
    latitude: comparacao.latitude,
    longitude: comparacao.longitude,
  );
}

/// Escolha do pin se a URL ainda está em alguma foto das comparações.
String? fotoPinNasComparacoes(
  String? escolhida,
  List<NovoCaseComparacao> comparacoes,
) {
  return fotoPinSeAindaPresente(escolhida, [
    for (final comparacao in comparacoes)
      for (final slot in comparacao.fotos) slot.url,
  ]);
}
