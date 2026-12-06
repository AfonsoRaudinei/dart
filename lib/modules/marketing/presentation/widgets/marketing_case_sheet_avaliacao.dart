part of 'marketing_case_sheet.dart';

class _AvaliacaoLivreReadOnlyCard extends StatefulWidget {
  final AvaliacaoItem avaliacao;
  final Color cardBg;
  final Color cardBorder;
  final Color titleColor;
  final Color hintColor;
  final bool isIos;

  const _AvaliacaoLivreReadOnlyCard({
    required this.avaliacao,
    required this.cardBg,
    required this.cardBorder,
    required this.titleColor,
    required this.hintColor,
    required this.isIos,
  });

  @override
  State<_AvaliacaoLivreReadOnlyCard> createState() =>
      _AvaliacaoLivreReadOnlyCardState();
}

class _AvaliacaoLivreReadOnlyCardState
    extends State<_AvaliacaoLivreReadOnlyCard> {
  String? _selectedParametroId;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final avaliacao = widget.avaliacao;
    final accent = widget.isIos ? v.iconStroke : context.themeAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: widget.cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: widget.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${avaliacao.titulo.isEmpty ? 'Avaliação' : avaliacao.titulo} — ${avaliacao.nomeLadoA} vs ${avaliacao.nomeLadoB}',
            style: TextStyle(
              color: widget.titleColor,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Média de ganho: ${_formatSigned(avaliacao.mediaGanhoPercent)}%',
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (avaliacao.cultura != null && avaliacao.cultura!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Cultura: ${avaliacao.cultura}',
              style: TextStyle(color: widget.hintColor, fontSize: 12),
            ),
          ],
          if (_fotosPreenchidasDoBloco(avaliacao).isNotEmpty) ...[
            const SizedBox(height: 10),
            _FotosCarrossel(
              fotos: _fotosPreenchidasDoBloco(avaliacao),
              titleColor: widget.titleColor,
            ),
          ],
          const SizedBox(height: 10),
          ...avaliacao.parametros.map(
            (parametro) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      parametro.titulo,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.titleColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${_formatValue(parametro.testemunha)} -> ${_formatValue(parametro.teste)}',
                    style: TextStyle(color: widget.titleColor, fontSize: 12),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    parametro.testemunha == 0
                        ? '--'
                        : '${_formatSigned(parametro.deltaPercent)}%',
                    style: TextStyle(
                      color: parametro.isNegativo
                          ? PremiumTokens.alertError
                          : accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (avaliacao.parametros.isNotEmpty) ...[
            const SizedBox(height: 10),
            ComparativoChart(
              parametros: avaliacao.parametros,
              selecionadoId: _selectedParametroId,
              onSelect: (id) => setState(() => _selectedParametroId = id),
              testemunhaLabel: avaliacao.nomeLadoA,
              testeLabel: avaliacao.nomeLadoB,
            ),
          ],
          if (avaliacao.observacoes != null &&
              avaliacao.observacoes!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              avaliacao.observacoes!,
              style: TextStyle(
                color: widget.titleColor,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _formatValue(double value) {
    return value.toStringAsFixed(1).replaceAll('.', ',');
  }

  static String _formatSigned(double value) {
    final formatted = value.toStringAsFixed(1).replaceAll('.', ',');
    return value >= 0 ? '+$formatted' : formatted;
  }
}

class _ComparacaoBlocosReadOnly extends StatelessWidget {
  final List<AvaliacaoItem> avaliacoes;
  final Color titleColor;

  const _ComparacaoBlocosReadOnly({
    required this.avaliacoes,
    required this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in avaliacoes) ...[
          if (item.titulo.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                item.titulo.trim(),
                style: TextStyle(
                  color: titleColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
          _FotosCarrossel(fotos: _fotosDoBloco(item), titleColor: titleColor),
          if (item.observacoes != null &&
              item.observacoes!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.observacoes!.trim(),
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: titleColor, height: 1.4),
            ),
          ],
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  List<_FotoComRotulo> _fotosDoBloco(AvaliacaoItem item) =>
      _fotosPreenchidasDoBloco(item);
}

/// Fotos preenchidas do bloco (A, B, C) com o rótulo de cada lado.
List<_FotoComRotulo> _fotosPreenchidasDoBloco(AvaliacaoItem item) {
  final fotos = <_FotoComRotulo>[];
  void add(String? url, String? rotulo) {
    final path = url?.trim() ?? '';
    if (path.isEmpty) return;
    fotos.add(_FotoComRotulo(path, rotulo?.trim() ?? ''));
  }

  add(item.fotoLadoAPath, item.nomeLadoA);
  add(item.fotoLadoBPath, item.nomeLadoB);
  add(item.fotoLadoCPath, item.nomeLadoC);
  return fotos;
}

/// Fotos de uma comparação: 1 foto ocupa a largura toda; 2 ou 3 viram um
/// carrossel horizontal com pontinhos. Cada instância guarda a própria página.
///
/// A foto aparece inteira (sem corte). Com 2+ fotos o carrossel passa sozinho;
/// um toque pausa/retoma. Com "reduzir movimento" ligado não há troca automática.
class _FotosCarrossel extends StatefulWidget {
  final List<_FotoComRotulo> fotos;
  final Color titleColor;

  const _FotosCarrossel({required this.fotos, required this.titleColor});

  @override
  State<_FotosCarrossel> createState() => _FotosCarrosselState();
}

class _FotosCarrosselState extends State<_FotosCarrossel> {
  static const _alturaMaximaFoto = 420.0;
  static const _intervalo = Duration(seconds: 4);
  static const _transicao = Duration(milliseconds: 600);
  static const _fonteRotulo = 11.0;
  static const _alturaLinhaRotulo = 1.2;
  static const _gapRotulo = 4.0;
  static const _fracaoViewport = 0.88;

  late PageController _controller = _novoController();
  int _pagina = 0;
  Timer? _timer;
  bool _pausado = false;
  bool _reduzirMovimento = false;

  bool get _carrossel => widget.fotos.length > 1;

  PageController _novoController() =>
      PageController(viewportFraction: _carrossel ? _fracaoViewport : 1);

  /// (Re)inicia a contagem; cada troca de página ganha o intervalo inteiro.
  void _agendar() {
    _timer?.cancel();
    _timer = null;
    if (!_carrossel || _pausado || _reduzirMovimento) return;
    _timer = Timer(_intervalo, _avancar);
  }

  void _avancar() {
    if (!mounted) return;
    final visivel =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (!visivel || !_controller.hasClients) return _agendar();
    _controller.animateToPage(
      (_pagina + 1) % widget.fotos.length,
      duration: _transicao,
      curve: Curves.easeInOut,
    );
    _agendar();
  }

  void _alternarPausa() {
    setState(() => _pausado = !_pausado);
    _agendar();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduzirMovimento = MediaQuery.disableAnimationsOf(context);
    _agendar();
  }

  @override
  void didUpdateWidget(_FotosCarrossel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.fotos.length > 1) != _carrossel) {
      _controller.dispose();
      _controller = _novoController();
    }
    if (_pagina >= widget.fotos.length) _pagina = 0;
    if (oldWidget.fotos.length != widget.fotos.length) _agendar();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fotos = widget.fotos;
    if (fotos.isEmpty) return const SizedBox.shrink();
    final v = SoloForteSheetVisuals.of(context);

    // O rótulo (1 linha) cresce com a fonte do sistema; a página acompanha.
    final linhaRotulo = MediaQuery.textScalerOf(
      context,
    ).scale(_fonteRotulo * _alturaLinhaRotulo).ceilToDouble();
    final extraRotulo = fotos.any((f) => f.rotulo.isNotEmpty)
        ? _gapRotulo + linhaRotulo
        : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) => ValueListenableBuilder<int>(
        valueListenable: MarketingCaseMarker.aspectRevision,
        builder: (context, _, __) {
          final largura = _carrossel
              ? constraints.maxWidth * _fracaoViewport - 8
              : constraints.maxWidth;
          // A foto mais "em pé" define a altura, para nenhuma ser cortada.
          final proporcao = fotos
              .map(
                (f) => MarketingCaseMarker.frameAspect(
                  MarketingCaseMarker.cachedAspect(f.url),
                ),
              )
              .reduce(math.min);
          final alturaFoto = math.min(largura / proporcao, _alturaMaximaFoto);
          if (!_carrossel) return _quadro(fotos.first, v, 0, alturaFoto);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                height: alturaFoto + extraRotulo,
                child: GestureDetector(
                  onTap: _alternarPausa,
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: fotos.length,
                    onPageChanged: (i) {
                      setState(() => _pagina = i);
                      _agendar();
                    },
                    // Altura flexível: acompanha a animação sem estourar.
                    itemBuilder: (_, i) => _quadro(fotos[i], v, 4, null),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _pontinhos(v),
            ],
          );
        },
      ),
    );
  }

  Widget _quadro(
    _FotoComRotulo foto,
    SoloForteSheetVisuals v,
    double gap,
    double? altura,
  ) {
    final imagem = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: v.cardBackground,
        child: MarketingCaseNetworkPhoto(
          url: foto.url,
          fit: BoxFit.contain,
          errorWidget: Center(
            child: Icon(
              Icons.image_not_supported_outlined,
              color: v.subtitleColor,
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gap),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (altura == null)
            Expanded(child: imagem)
          else
            SizedBox(height: altura, child: imagem),
          if (foto.rotulo.isNotEmpty) ...[
            const SizedBox(height: _gapRotulo),
            Text(
              foto.rotulo,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: widget.titleColor,
                fontSize: _fonteRotulo,
                height: _alturaLinhaRotulo,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pontinhos(SoloForteSheetVisuals v) {
    final total = widget.fotos.length;
    return Semantics(
      container: true,
      label: 'Foto ${_pagina + 1} de $total',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!_reduzirMovimento) ...[
              GestureDetector(
                key: const ValueKey('foto-pausa'),
                behavior: HitTestBehavior.opaque,
                onTap: _alternarPausa,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    _pausado ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    size: 18,
                    color: v.subtitleColor,
                  ),
                ),
              ),
            ],
            for (var i = 0; i < total; i++)
              AnimatedContainer(
                key: ValueKey('foto-pontinho-$i'),
                duration: const Duration(milliseconds: 180),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _pagina ? 18 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == _pagina
                      ? v.iconStroke
                      : v.subtitleColor.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fotos do case Resultado (sem rótulo) no mesmo carrossel das comparações.
class _FotosResultadoCarrossel extends StatelessWidget {
  final List<String> urls;
  final Color titleColor;

  const _FotosResultadoCarrossel({
    required this.urls,
    required this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: _FotosCarrossel(
        fotos: [for (final url in urls) _FotoComRotulo(url, '')],
        titleColor: titleColor,
      ),
    );
  }
}

class _FotoComRotulo {
  final String url;
  final String rotulo;

  const _FotoComRotulo(this.url, this.rotulo);
}

class _MetricaItem {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricaItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
}
