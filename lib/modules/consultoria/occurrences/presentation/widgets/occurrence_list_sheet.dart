import 'dart:convert';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:flutter/material.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../domain/occurrence.dart';
import '../../domain/occurrence_amostra_solo.dart';
import '../../domain/occurrence_campo_nivel.dart';
import '../../domain/occurrence_soy_age.dart';
import '../../presentation/controllers/occurrence_controller.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup.dart';
import 'package:soloforte_app/core/contracts/i_visit_session_lookup_provider.dart';
import './occurrence_filters.dart';
import './occurrence_fenologia_data.dart';
import '../../domain/occurrence_andamento.dart';
import './occurrence_photo_gallery.dart';
import '../../domain/occurrence_photo_paths.dart';

final _activeVisitSessionProvider =
    FutureProvider.autoDispose<VisitSessionSummary?>(
      (ref) => ref.watch(visitSessionLookupProvider).getActiveSession(),
    );

/// Bottom Sheet com lista de ocorrências filtrada por viewport
class OccurrenceListSheet extends ConsumerStatefulWidget {
  final LatLngBounds? mapBounds;
  final VoidCallback? onClose;
  final Function(Occurrence)? onOccurrenceTap;
  final VoidCallback? onRequestNewOccurrence;
  // R1+R2: parâmetros para uso encapsulado em DraggableScrollableSheet
  final ScrollController? scrollController;
  final bool showHandle;
  final bool showDecoration;

  const OccurrenceListSheet({
    super.key,
    this.mapBounds,
    this.onClose,
    this.onOccurrenceTap,
    this.onRequestNewOccurrence,
    this.scrollController,
    this.showHandle = true,
    this.showDecoration = true,
  });

  @override
  ConsumerState<OccurrenceListSheet> createState() =>
      _OccurrenceListSheetState();
}

class _OccurrenceListSheetState extends ConsumerState<OccurrenceListSheet> {
  OccurrenceFilters _filters = const OccurrenceFilters();
  Occurrence? _selectedOccurrence;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final occurrencesAsync = ref.watch(occurrencesListProvider);
    final visitState = ref.watch(_activeVisitSessionProvider);
    final activeVisitId = visitState.value?.isActive == true
        ? visitState.value!.id
        : null;
    final isIos = v.isIos;
    final sheetBg = v.sheetBackground;
    final handleColor = v.handleColor;
    final titleColor = v.titleColor;
    final closeColor = isIos ? v.arrowColor : v.subtitleColor;
    final dividerColor = v.dividerColor;
    final sheetRadius = v.sheetRadius;

    return Stack(
      children: [
        Container(
          decoration: widget.showDecoration
              ? BoxDecoration(
                  color: sheetBg,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(sheetRadius),
                    topRight: Radius.circular(sheetRadius),
                  ),
                  border: isIos
                      ? Border(top: BorderSide(color: v.sheetBorder))
                      : null,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 20,
                      offset: const Offset(0, -5),
                    ),
                  ],
                )
              : null,
          child: Column(
            mainAxisSize: widget.showDecoration
                ? MainAxisSize.min
                : MainAxisSize.max,
            children: [
              // Drag handle — suprimido quando encapsulado em modal
              if (widget.showHandle) ...[
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: v.handleSize.width,
                  height: v.handleSize.height,
                  decoration: BoxDecoration(
                    color: handleColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Ocorrências',
                        style: Theme.of(context).textTheme.titleMedium!
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color: titleColor,
                            ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: closeColor),
                      onPressed: widget.onClose ?? () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: dividerColor),
              // Filtros
              OccurrenceFilterSelector(
                filters: _filters,
                activeVisitId: activeVisitId,
                onChanged: (newFilters) {
                  setState(() => _filters = newFilters);
                },
              ),
              Divider(height: 1, color: context.premiumHairline),
              // Lista
              Flexible(
                child: occurrencesAsync.when(
                  data: (allOccurrences) {
                    final inViewport = widget.mapBounds != null
                        ? allOccurrences.where((occ) {
                            final coords = occ.getCoordinates();
                            if (coords == null) return false;
                            final point = LatLng(
                              coords['lat']!,
                              coords['long']!,
                            );
                            return widget.mapBounds!.contains(point);
                          }).toList()
                        : allOccurrences;

                    // Aplicar filtros
                    final filtered = inViewport
                        .where(
                          (occ) => _filters.matches(
                            occ,
                            activeVisitId: activeVisitId,
                          ),
                        )
                        .toList();

                    // Ordenar: visita ativa primeiro, depois mais recentes
                    filtered.sort((a, b) {
                      // Primeiro: ocorrências da visita ativa
                      if (activeVisitId != null) {
                        final aInVisit = a.visitSessionId == activeVisitId;
                        final bInVisit = b.visitSessionId == activeVisitId;
                        if (aInVisit && !bInVisit) return -1;
                        if (!aInVisit && bInVisit) return 1;
                      }
                      // Depois: mais recentes primeiro
                      return b.createdAt.compareTo(a.createdAt);
                    });

                    if (filtered.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 48,
                                color: context.premiumTextTertiary,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _filters.hasAnyFilter
                                    ? 'Nenhuma ocorrência com os filtros ativos'
                                    : 'Nenhuma ocorrência nesta área',
                                style: Theme.of(context).textTheme.bodyMedium!
                                    .copyWith(
                                      color: context.premiumTextSecondary,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                              if (_filters.hasAnyFilter) ...[
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: () {
                                    setState(() => _filters = _filters.clear());
                                  },
                                  child: const Text('Limpar filtros'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      controller: widget.scrollController,
                      shrinkWrap: widget.scrollController == null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final occ = filtered[index];
                        final isSelected = _selectedOccurrence?.id == occ.id;
                        return _OccurrenceListItem(
                          occurrence: occ,
                          isSelected: isSelected,
                          activeVisitId: activeVisitId,
                          onTap: () {
                            if (isSelected) {
                              // Segundo tap: notificar para abrir editor
                              widget.onOccurrenceTap?.call(occ);
                            } else {
                              // Primeiro tap: marcar como selecionado
                              setState(() => _selectedOccurrence = occ);
                              // Notificar para centralizar no mapa
                              widget.onOccurrenceTap?.call(occ);
                            }
                          },
                        );
                      },
                    );
                  },
                  loading: () => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: CircularProgressIndicator(
                        color: context.themeAccent,
                      ),
                    ),
                  ),
                  error: (err, stack) => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: Text(
                        'Erro ao carregar ocorrências',
                        style: TextStyle(color: Color(0xFFFF3B30)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class OccurrenceHistoryListTile extends StatelessWidget {
  const OccurrenceHistoryListTile({
    super.key,
    required this.occurrence,
    required this.onTap,
    this.isCurrent = false,
    this.showCategoryIcon = true,
    this.dateAsTitle = false,
  });

  final Occurrence occurrence;
  final VoidCallback onTap;
  final bool isCurrent;

  /// `true` usa data e hora como título (a categoria desce para a linha de
  /// baixo) e só mostra o selo de sincronização quando há pendência. Para
  /// listas de registros da mesma categoria, que só se distinguem pela data.
  final bool dateAsTitle;

  /// `false` tira os emojis de categoria (bloco sem foto e primeira linha);
  /// o nome da categoria segue em texto. Usado onde vários itens dividem um
  /// ponto.
  final bool showCategoryIcon;

  @override
  Widget build(BuildContext context) {
    return _OccurrenceListItem(
      occurrence: occurrence,
      isSelected: isCurrent,
      onTap: onTap,
      showCategoryIcon: showCategoryIcon,
      dateAsTitle: dateAsTitle,
    );
  }
}

class _OccurrenceListItem extends StatelessWidget {
  final Occurrence occurrence;
  final bool isSelected;
  final String? activeVisitId;
  final VoidCallback onTap;
  final bool showCategoryIcon;
  final bool dateAsTitle;

  const _OccurrenceListItem({
    required this.occurrence,
    required this.isSelected,
    required this.onTap,
    this.activeVisitId,
    this.showCategoryIcon = true,
    this.dateAsTitle = false,
  });

  // ── Helpers ──────────────────────────────────────────────────

  Color _catColor(OccurrenceCategory cat) {
    switch (cat) {
      case OccurrenceCategory.doenca:
        return const Color(0xFF34C759);
      case OccurrenceCategory.insetos:
        return const Color(0xFFFF2D55);
      case OccurrenceCategory.daninhas:
        return const Color(0xFFFF9500);
      case OccurrenceCategory.nutricional:
        return const Color(0xFF8E8E93);
      case OccurrenceCategory.agua:
        return const Color(0xFF30B0C7);
      case OccurrenceCategory.amostraSolo:
        return const Color(0xFF8B5CF6);
      case OccurrenceCategory.plantio:
        return const Color(0xFFA16207);
      case OccurrenceCategory.nodulos:
        return const Color(0xFFD81B60);
      case OccurrenceCategory.areaVisitada:
        return const Color(0xFF607D8B);
    }
  }

  List<OccurrenceCategory> _activeCategories() {
    if (occurrence.categoriasJson != null) {
      try {
        final list = jsonDecode(occurrence.categoriasJson!) as List;
        return list
            .map((s) => OccurrenceCategory.fromString(s as String))
            .toList();
      } catch (_) {
        // JSON legado inválido: usa category simples como fallback.
      }
    }
    if (occurrence.category != null) {
      return [OccurrenceCategory.fromString(occurrence.category)];
    }
    return [];
  }

  String? _firstMetricLabel() {
    if (occurrence.metricasJson == null) return null;
    try {
      final map = jsonDecode(occurrence.metricasJson!) as Map<String, dynamic>;
      for (final catEntry in map.entries) {
        final metrics = catEntry.value as Map<String, dynamic>;
        for (final m in metrics.entries) {
          if (m.key == 'incidencia' || m.key == 'severidade') continue;
          final metricValue = m.value as int;
          if (metricValue > 0) {
            final nodulo = nodulosValueLabel(m.key, metricValue);
            if (nodulo != null) {
              return '${kNodulosTitles[m.key]}: $nodulo';
            }
            return '${_metricDisplayName(m.key)}: ${kSliderLabels[metricValue.clamp(0, 3)]}';
          }
        }
      }
    } catch (_) {
      // Métrica opcional inválida: omite o resumo sem bloquear a lista.
    }
    return null;
  }

  String _metricDisplayName(String key) {
    switch (key) {
      case 'incidencia':
        return 'Incidência';
      case 'severidade':
        return 'Severidade';
      case 'desfolha':
        return 'Desfolha';
      case 'infestacao':
        return 'Infestação';
      case 'acamamento':
        return 'Acamamento';
      case 'status':
        return 'Status Hídrico';
      default:
        return key;
    }
  }

  Color _syncColor() {
    switch (occurrence.syncStatus) {
      case 'synced':
        return const Color(0xFF34C759);
      case 'updated':
        return const Color(0xFF30B0C7);
      case 'deleted':
        return const Color(0xFFFF3B30);
      default:
        return const Color(0xFFFF9500); // local
    }
  }

  String _syncLabel() {
    switch (occurrence.syncStatus) {
      case 'synced':
        return 'Sincronizado';
      case 'updated':
        return 'Atualizado';
      case 'deleted':
        return 'Excluído';
      default:
        return 'Local';
    }
  }

  String _formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final mo = date.month.toString().padLeft(2, '0');
    final h = date.hour.toString().padLeft(2, '0');
    final mi = date.minute.toString().padLeft(2, '0');
    return '$d/$mo/${date.year} $h:$mi';
  }

  String _estadioComIdadeLabel(Occurrence occurrence) =>
      occurrenceEstadioDisplay(occurrence);

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final cats = _activeCategories();
    final primaryCat = cats.isNotEmpty
        ? cats.first
        : OccurrenceCategory.fromString(occurrence.category);
    final color = _catColor(primaryCat);
    final isDraft = occurrence.status == 'draft';
    final isFromVisit =
        occurrence.visitSessionId == activeVisitId && activeVisitId != null;
    final estadioLinha = _estadioComIdadeLabel(occurrence);
    final firstMetric = _firstMetricLabel();
    final campoNivel = resolveCampoNivelLista(occurrence);
    final amostraTramite = OccurrenceAmostraTramite.fromStorage(
      occurrence.amostraTramite,
    );
    final campoSliderMax = maxIncidenciaSeveridadeSlider(occurrence);
    final campoAcimaLimite = occurrenceCampoNivelAcimaDoLimite(occurrence);
    final syncColor = _syncColor();
    final hasPhoto = allPhotoPaths(occurrence).isNotEmpty;
    final isIos = v.isIos;
    final cardBg = isSelected ? color.withValues(alpha: .08) : v.cardBackground;
    final cardBorder = isSelected ? color : (v.cardBorder);
    final secondaryText = v.subtitleColor;
    final mutedText = v.subtitleColor;
    final cardRadius = v.cardRadius;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: cardBorder, width: isSelected ? 1.5 : 1),
          borderRadius: BorderRadius.circular(cardRadius),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Thumbnail ou ícone ──────────────────────────────────
            if (hasPhoto || showCategoryIcon)
              ClipRRect(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(cardRadius),
                  bottomLeft: Radius.circular(cardRadius),
                ),
                child: hasPhoto
                    ? OccurrenceCoverThumbnail(
                        occurrence: occurrence,
                        width: 60,
                        height: 80,
                        fallback: showCategoryIcon
                            ? _CategoryIcon(cat: primaryCat, color: color)
                            : const SizedBox(width: 60, height: 80),
                      )
                    : _CategoryIcon(cat: primaryCat, color: color),
              ),
            SizedBox(width: hasPhoto || showCategoryIcon ? 10 : 12),

            // ── Conteúdo ─────────────────────────────────────────
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Linha 1: categorias + badges
                    Row(
                      children: [
                        // Emojis das categorias ativas
                        if (showCategoryIcon) ...[
                          ...cats
                              .take(3)
                              .map(
                                (c) => Padding(
                                  padding: const EdgeInsets.only(right: 2),
                                  child: Text(
                                    c.emoji,
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                              ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            dateAsTitle
                                ? _formatDate(occurrence.createdAt)
                                : cats.map((c) => c.label).join(' + '),
                            style: dateAsTitle
                                ? TextStyle(
                                    color: v.titleColor,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  )
                                : TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isDraft)
                          const _MiniChip(
                            label: 'Rascunho',
                            color: Color(0xFFFF9500),
                          )
                        else
                          _MiniChip(
                            label: occurrence.andamentoLabel,
                            color: occurrenceAndamentoChipColor(
                              occurrence.andamentoEnum,
                            ),
                          ),
                        if (occurrence.pendingClientLink)
                          const _MiniChip(
                            label: 'Pendente vínculo',
                            color: Color(0xFFFF9500),
                          ),
                      ],
                    ),

                    if (dateAsTitle) ...[
                      const SizedBox(height: 2),
                      Text(
                        cats.map((c) => c.label).join(' + '),
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    // Linha 2: estádio + cultivar
                    if (estadioLinha.isNotEmpty ||
                        occurrence.cultivar != null) ...[
                      const SizedBox(height: 4),
                      // Wrap: a cultivar desce de linha quando o estádio é longo.
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (estadioLinha.isNotEmpty)
                            _MiniChip(
                              label: '📊 $estadioLinha',
                              color: isIos ? v.iconStroke : context.themeAccent,
                            ),
                          if (occurrence.cultivar != null)
                            Text(
                              occurrence.cultivar!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: secondaryText,
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ],

                    if (occurrenceIsAmostraSolo(occurrence) &&
                        amostraTramite != null) ...[
                      const SizedBox(height: 4),
                      _MiniChip(
                        label: amostraTramite.label,
                        color: const Color(0xFF8B5CF6),
                      ),
                    ],

                    // Linha 3: description
                    if (occurrence.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        occurrence.description,
                        style: TextStyle(color: secondaryText, fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (!isDraft &&
                        (occurrence.responsavelNome?.trim().isNotEmpty ??
                            false)) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Resp.: ${occurrence.responsavelNome!.trim()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: mutedText, fontSize: 11),
                      ),
                    ],

                    // Linha 4: nível de campo (incidência/severidade) ou outra métrica
                    if (campoNivel != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          _MiniChip(
                            label: campoNivel.displayLabel,
                            color:
                                campoSliderMax != null &&
                                    campoSliderMax >= 1 &&
                                    campoSliderMax <= 3
                                ? kSliderColors[campoSliderMax]
                                : color,
                          ),
                          if (campoAcimaLimite) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 16,
                              color: PremiumTokens.alertError,
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'Acima do limite',
                              style: TextStyle(
                                color: PremiumTokens.alertError,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ] else if (firstMetric != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        firstMetric,
                        style: TextStyle(
                          color: color.withValues(alpha: .8),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],

                    // Linha 5: data + badges
                    if (!dateAsTitle ||
                        isFromVisit ||
                        occurrence.syncStatus != 'synced') ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (isFromVisit)
                            _MiniChip(
                              label: '✓ Em Visita',
                              color: isIos ? v.iconStroke : context.themeAccent,
                            ),
                          const Spacer(),
                          // Sync badge
                          if (!dateAsTitle || occurrence.syncStatus != 'synced')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: syncColor.withValues(alpha: .15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                _syncLabel(),
                                style: TextStyle(
                                  color: syncColor,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          if (!dateAsTitle) ...[
                            const SizedBox(width: 6),
                            Text(
                              _formatDate(occurrence.createdAt),
                              style: TextStyle(color: mutedText, fontSize: 10),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Widgets auxiliares do card ──────────────────────────────────────────────────

class _CategoryIcon extends StatelessWidget {
  final OccurrenceCategory cat;
  final Color color;
  const _CategoryIcon({required this.cat, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 60,
    height: 80,
    color: color.withValues(alpha: .1),
    child: Center(child: Text(cat.emoji, style: const TextStyle(fontSize: 28))),
  );
}

class _MiniChip extends StatelessWidget {
  final String label;
  final Color color;
  const _MiniChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold),
    ),
  );
}
