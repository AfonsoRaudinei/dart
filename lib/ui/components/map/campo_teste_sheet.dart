import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import '../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../core/utils/area_display_format.dart';
import '../../../modules/drawing/data/data_sources/drawing_local_store.dart';
import '../../../modules/drawing/domain/drawing_utils.dart';
import '../../../modules/drawing/domain/models/drawing_models.dart';
import '../../../modules/drawing/domain/models/teste_execucao.dart';
import '../../../modules/marketing/domain/entities/marketing_case.dart';
import '../../../modules/marketing/presentation/providers/marketing_providers.dart';
import '../../../modules/marketing/presentation/widgets/marketing_case_sheet.dart';
import '../../theme/premium/design_tokens.dart';

/// Toque no contorno vermelho do teste: dados do teste e as avaliações
/// ligadas a ele, em sequência. As ferramentas de desenho ficam atrás de
/// "Editar contorno".
Future<void> showCampoTesteSheet({
  required BuildContext context,
  required DrawingFeature feature,
  required VoidCallback onEditContour,
}) {
  return showSoloForteSheet<void>(
    context: context,
    maxHeightFraction: 0.85,
    builder: (sheetContext) => CampoTesteSheet(
      feature: feature,
      onEditContour: () {
        Navigator.of(sheetContext).maybePop();
        onEditContour();
      },
    ),
  );
}

/// Avaliações do teste, da mais antiga para a mais nova: as ligadas pelo
/// `drawing_id` e, para casos antigos sem vínculo, as cujo pin cai dentro do
/// contorno. Caso ligado a outro desenho nunca entra por posição.
@visibleForTesting
List<MarketingCase> avaliacoesDoTeste(
  Iterable<MarketingCase> cases,
  DrawingFeature teste,
) {
  final aneis = _aneisExternos(teste.geometry);
  bool dentro(MarketingCase c) {
    final id = c.drawingId?.trim();
    if (id != null && id.isNotEmpty) return id == teste.id;
    final ponto = LatLng(c.lat, c.lng);
    return aneis.any((anel) => DrawingUtils.isPointInPolygon(ponto, anel));
  }

  final lista = [
    for (final c in cases)
      if (c.ativo && c.deletadoEm == null && dentro(c)) c,
  ];
  lista.sort(
    (a, b) => (a.dataCase ?? a.criadoEm).compareTo(b.dataCase ?? b.criadoEm),
  );
  return lista;
}

List<List<List<double>>> _aneisExternos(DrawingGeometry g) {
  if (g is DrawingPolygon) {
    return g.coordinates.isEmpty ? const [] : [g.coordinates.first];
  }
  if (g is DrawingMultiPolygon) {
    return [
      for (final poligono in g.coordinates)
        if (poligono.isNotEmpty) poligono.first,
    ];
  }
  return const [];
}

/// Ganho médio (%) do caso: média das comparações com parâmetros.
@visibleForTesting
double? ganhoDoCaso(MarketingCase c) {
  final comParametros = [
    for (final item in c.avaliacoesLivres)
      if (item.parametros.isNotEmpty) item,
  ];
  if (comParametros.isNotEmpty) {
    final soma = comParametros.fold<double>(
      0,
      (s, item) => s + item.mediaGanhoPercent,
    );
    return soma / comParametros.length;
  }
  return c.parametros.isEmpty ? null : c.mediaGanhoPercent;
}

/// Média do ganho entre as avaliações que têm parâmetros; null se nenhuma.
@visibleForTesting
double? ganhoMedioDoTeste(Iterable<MarketingCase> casos) {
  final ganhos = [
    for (final c in casos)
      if (ganhoDoCaso(c) != null) ganhoDoCaso(c)!,
  ];
  if (ganhos.isEmpty) return null;
  return ganhos.fold<double>(0, (a, b) => a + b) / ganhos.length;
}

/// Título do sheet: o produto avaliado ("A", ou "A +N" se houver outros);
/// sem avaliações, o nome do desenho ou "Campo de teste".
@visibleForTesting
String tituloDoTeste(List<MarketingCase> casos, String nomeDesenho) {
  final produtos = <String>[];
  for (final c in casos) {
    final p = c.produtoUtilizado.trim();
    if (p.isNotEmpty && !produtos.contains(p)) produtos.add(p);
  }
  if (produtos.isEmpty) {
    final nome = nomeDesenho.trim();
    return nome.isEmpty || nome == 'Teste' ? 'Campo de teste' : nome;
  }
  return produtos.length == 1
      ? produtos.first
      : '${produtos.first} +${produtos.length - 1}';
}

String formatGanho(double g) =>
    '${g >= 0 ? '+' : ''}${g.toStringAsFixed(1).replaceAll('.', ',')}%';

class CampoTesteSheet extends ConsumerWidget {
  const CampoTesteSheet({
    super.key,
    required this.feature,
    required this.onEditContour,
  });

  final DrawingFeature feature;
  final VoidCallback onEditContour;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = SoloForteSheetVisuals.of(context);
    final casos = ref.watch(marketingCasesProvider);
    final lista = avaliacoesDoTeste(casos.valueOrNull ?? const [], feature);
    final ganhoMedio = ganhoMedioDoTeste(lista);
    final titulo = tituloDoTeste(lista, feature.properties.nome);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        // Folga embaixo: o botão de menu flutuante fica à direita, sobre o sheet.
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFE11D48),
                      width: 2.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: v.titleColor,
                          fontSize: v.titleFontSize,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Campo de teste · ${formatHectares(feature.properties.areaHa)}',
                        style: TextStyle(color: v.subtitleColor, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (ganhoMedio != null) ...[
              const SizedBox(height: 16),
              _ResumoGanho(ganho: ganhoMedio, avaliacoes: lista.length),
            ],
            const SizedBox(height: 14),
            _DadosDoTeste(drawingId: feature.id),
            const SizedBox(height: 18),
            casos.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => _Vazio(
                texto: 'Não foi possível carregar as avaliações.',
                cor: v.subtitleColor,
              ),
              data: (todos) {
                final lista = avaliacoesDoTeste(todos, feature);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      lista.isEmpty
                          ? 'AVALIAÇÕES'
                          : 'AVALIAÇÕES · ${lista.length}',
                      style: TextStyle(
                        color: v.sectionLabelColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (lista.isEmpty)
                      _Vazio(
                        texto: 'Nenhuma avaliação ligada a este teste ainda.',
                        cor: v.subtitleColor,
                      )
                    else
                      for (var i = 0; i < lista.length; i++)
                        _AvaliacaoLinha(ordem: i + 1, caso: lista[i]),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onEditContour,
                style: TextButton.styleFrom(
                  foregroundColor: v.ghostText,
                  minimumSize: const Size(0, 44),
                ),
                child: const Text('Editar contorno'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Resultado do teste em um número: ganho médio e quantas avaliações o formam.
class _ResumoGanho extends StatelessWidget {
  const _ResumoGanho({required this.ganho, required this.avaliacoes});

  final double ganho;
  final int avaliacoes;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final positivo = ganho >= 0;
    final cor = positivo
        ? (v.isDark
              ? PremiumTokens.brandGreenDark
              : PremiumTokens.brandGreenAccessible)
        : PremiumTokens.alertError;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          formatGanho(ganho),
          style: TextStyle(
            color: cor,
            fontSize: 34,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            avaliacoes == 1
                ? 'ganho médio · 1 avaliação'
                : 'ganho médio · $avaliacoes avaliações',
            style: TextStyle(color: v.subtitleColor, fontSize: 14),
          ),
        ),
      ],
    );
  }
}

/// Talhão e implementação do teste, quando existem.
class _DadosDoTeste extends StatelessWidget {
  const _DadosDoTeste({required this.drawingId});

  final String drawingId;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return FutureBuilder<List<TesteExecucao>>(
      future: TesteExecucaoLocalStore().findByDrawingId(drawingId),
      builder: (context, snap) {
        final execucoes = snap.data ?? const <TesteExecucao>[];
        final linhas = <(String, String)>[
          for (final e in execucoes) ...[
            if (e.talhao?.trim().isNotEmpty == true)
              ('Talhão', e.talhao!.trim()),
            if (e.implementacao?.trim().isNotEmpty == true)
              ('Implementação', e.implementacao!.trim()),
          ],
        ];
        if (linhas.isEmpty) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: v.cardBackground,
            borderRadius: BorderRadius.circular(v.cardRadius),
            border: Border.all(color: v.cardBorder),
          ),
          child: Column(
            children: [
              for (final (rotulo, valor) in linhas)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          rotulo,
                          style: TextStyle(
                            color: v.subtitleColor,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          valor,
                          style: TextStyle(
                            color: v.titleColor,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Vazio extends StatelessWidget {
  const _Vazio({required this.texto, required this.cor});

  final String texto;
  final Color cor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(texto, style: TextStyle(color: cor, fontSize: 14)),
    );
  }
}

class _AvaliacaoLinha extends StatelessWidget {
  const _AvaliacaoLinha({required this.ordem, required this.caso});

  final int ordem;
  final MarketingCase caso;

  static String? _foto(MarketingCase c) {
    for (final item in c.avaliacoesLivres) {
      for (final foto in item.fotos) {
        if (foto.url.isNotEmpty) return foto.url;
      }
    }
    for (final url in [c.fotoPrincipalUrl, c.fotoAntesUrl]) {
      if (url != null && url.trim().isNotEmpty) return url.trim();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final foto = _foto(caso);
    final ganho = ganhoDoCaso(caso);
    final data = DateFormat(
      'dd/MM/yyyy',
    ).format(caso.dataCase ?? caso.criadoEm);
    final positivo = ganho != null && ganho >= 0;
    final corGanho = positivo
        ? (v.isDark
              ? PremiumTokens.brandGreenDark
              : PremiumTokens.brandGreenAccessible)
        : PremiumTokens.alertError;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: v.cardBackground,
        borderRadius: BorderRadius.circular(v.cardRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(v.cardRadius),
          onTap: () => MarketingCaseSheet.show(context, caso),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(v.cardRadius),
              border: Border.all(color: v.cardBorder),
            ),
            child: Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: v.iconStroke.withValues(alpha: 0.14),
                  ),
                  child: Text(
                    '$ordem',
                    style: TextStyle(
                      color: v.iconStroke,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: foto == null
                        ? ColoredBox(color: v.inputFill)
                        : Image.network(
                            foto,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                ColoredBox(color: v.inputFill),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        caso.produtoUtilizado,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: v.titleColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        caso.produtorFazenda,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: v.subtitleColor, fontSize: 12),
                      ),
                      Text(
                        data,
                        maxLines: 1,
                        style: TextStyle(color: v.subtitleColor, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (ganho != null)
                      Text(
                        formatGanho(ganho),
                        style: TextStyle(
                          color: corGanho,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    Text(
                      'Ver relatório',
                      style: TextStyle(
                        color: v.iconStroke,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
