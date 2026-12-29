import 'dart:async';

import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/sheet_close_button.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/contracts/i_active_visit_context_lookup.dart';
import '../../../../core/design/sf_icons.dart';
import '../../../../core/state/map_ui_providers.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../modules/consultoria/occurrences/presentation/coordinators/occurrence_close_coordinator.dart';
import '../../../../modules/consultoria/occurrences/presentation/coordinators/occurrence_form_guard.dart';
import '../../../../modules/consultoria/occurrences/presentation/controllers/occurrence_controller.dart';
import '../../../../modules/consultoria/occurrences/presentation/providers/occurrence_draft_provider.dart';
import '../../../../modules/consultoria/occurrences/presentation/widgets/occurrence_creation_sheet.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../occurrence_talhao_prefill.dart';
import '../../../../modules/marketing/domain/entities/campo_teste_case_seed.dart';
import '../../../../modules/marketing/domain/entities/marketing_case.dart';
import '../../../../modules/marketing/domain/enums/case_tipo.dart';
import '../../premium/premium_motion.dart';
import '../../../screens/map/campo_teste_case_handoff.dart';
import '../../../screens/map/controllers/map_sheet_controller.dart';
import '../../../../modules/marketing/presentation/screens/novo_case_type_sheets.dart';
import '../../../screens/map/handlers/novo_case_modal_launcher.dart';
import '../map_occurrence_post_create.dart';

/// O que marcar no ponto do mapa. A escolha fica no topo da mesma ficha.
enum MapMarkKind { resultado, antesDepois, avaliacao, ocorrencia }

const _visibleMarkKinds = <MapMarkKind>[
  MapMarkKind.resultado,
  MapMarkKind.antesDepois,
  MapMarkKind.ocorrencia,
];

/// Uma ficha: quatro opções no topo, campos da opção escolhida embaixo.
class MapMarkSheet extends ConsumerStatefulWidget {
  final LatLng position;
  final ActiveVisitContext? visitContext;
  final VoidCallback onClose;
  final BuildContext hostContext;
  final WidgetRef hostRef;
  final MapMarkKind? initialKind;
  final CampoTesteCaseSeed? campoTeste;

  /// Chamado só quando a ocorrência é salva (não nos cases de marketing).
  final Future<void> Function(String occurrenceId)? onOccurrenceCreated;

  const MapMarkSheet({
    super.key,
    required this.position,
    required this.visitContext,
    required this.onClose,
    required this.hostContext,
    required this.hostRef,
    this.initialKind,
    this.campoTeste,
    this.onOccurrenceCreated,
  });

  static Future<void> show({
    required BuildContext context,
    required WidgetRef ref,
    required LatLng position,
    Future<void> Function(String occurrenceId)? onOccurrenceCreated,
    MapMarkKind? initialKind,
    CampoTesteCaseSeed? campoTeste,
  }) async {
    final visit = await NovoCaseModalLauncher.loadActiveVisitContext(
      ref,
      position: position,
    );
    if (!context.mounted) return;
    await showSoloForteSheet<void>(
      context: context,
      showDragHandle: false,
      enableDrag: false,
      maxHeightFraction: 0.92,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => MapMarkSheet(
        position: position,
        visitContext: visit,
        onOccurrenceCreated: onOccurrenceCreated,
        hostContext: context,
        hostRef: ref,
        initialKind: initialKind,
        campoTeste: campoTeste,
        onClose: () => Navigator.of(sheetContext).pop(),
      ),
    );
  }

  @override
  ConsumerState<MapMarkSheet> createState() => _MapMarkSheetState();
}

class _MapMarkSheetState extends ConsumerState<MapMarkSheet> {
  late MapMarkKind _kind;
  OccurrenceFormGuard? _occurrenceGuard;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind ?? MapMarkKind.ocorrencia;
    if (_kind == MapMarkKind.avaliacao) {
      _kind = MapMarkKind.antesDepois;
    }
    _occurrenceGuard = _kind == MapMarkKind.ocorrencia
        ? OccurrenceFormGuard()
        : null;
  }

  void _startCampoTeste() {
    final hostRef = widget.hostRef;
    final hostContext = widget.hostContext;
    final kind = _kind == MapMarkKind.resultado
        ? CampoTesteCaseKind.resultado
        : CampoTesteCaseKind.avaliacao;
    hostRef.read(campoTesteCaseResumeProvider.notifier).state =
        CampoTesteCaseResume(kind: kind, fallbackPosition: widget.position);
    widget.onClose();
    unawaited(
      MapSheetController.armCampoTeste(hostContext, hostRef, (state, reason) {
        hostRef.read(mapSheetStateProvider.notifier).state = state;
      }),
    );
  }

  void _select(MapMarkKind kind) {
    final resolved = kind == MapMarkKind.avaliacao
        ? MapMarkKind.antesDepois
        : kind;
    if (resolved == _kind) return;
    HapticFeedback.selectionClick();
    setState(() {
      _kind = resolved;
      _occurrenceGuard = resolved == MapMarkKind.ocorrencia
          ? OccurrenceFormGuard()
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.88;
    final v = SoloForteSheetVisuals.of(context);
    final bg = v.sheetBackground;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: v.sheetShadows,
      ),
      child: Material(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: v.sheetGradient),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: v.handleColor,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _MarkKindToggleBar(
                      selected: _kind,
                      labelFor: _label,
                      iconFor: _icon,
                      onSelected: _select,
                    ),
                    Expanded(child: _body()),
                  ],
                ),
                // Fechar no canto superior do sheet, em vermelho (toque de destaque).
                Positioned(
                  top: 0,
                  right: 8,
                  child: SheetCloseButton(
                    key: const Key('map_mark_sheet_close'),
                    tooltip: 'Fechar',
                    color: const Color(0xFFFF3B30),
                    size: 22,
                    hitSize: 48,
                    onPressed: _requestClose,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Fecha o sheet; na aba Ocorrência pede confirmação se há dados digitados.
  Future<void> _requestClose() async {
    if (_kind == MapMarkKind.ocorrencia) {
      final guard = _occurrenceGuard;
      if (guard != null) {
        final canClose = await OccurrenceCloseCoordinator.confirmDiscardIfDirty(
          context,
          guard: guard,
        );
        if (!canClose || !mounted) return;
      }
      clearOccurrenceDraft(
        ref,
        widget.position.latitude,
        widget.position.longitude,
      );
    }
    widget.onClose();
  }

  Widget _body() {
    final kind = _kind;
    final lat = widget.position.latitude;
    final lng = widget.position.longitude;
    switch (kind) {
      case MapMarkKind.resultado:
      case MapMarkKind.antesDepois:
      case MapMarkKind.avaliacao:
        return KeyedSubtree(
          key: ValueKey(kind),
          child: PremiumEntrance(child: _caseForm(kind, lat, lng)),
        );
      case MapMarkKind.ocorrencia:
        return KeyedSubtree(
          key: ValueKey(kind),
          child: PremiumEntrance(
            child: _occurrenceForm(lat: lat, lng: lng),
          ),
        );
    }
  }

  Widget _caseForm(MapMarkKind kind, double lat, double lng) {
    final tipo = switch (kind) {
      MapMarkKind.resultado => CaseTipo.resultado,
      MapMarkKind.antesDepois => CaseTipo.antesDepois,
      MapMarkKind.avaliacao => CaseTipo.antesDepois,
      MapMarkKind.ocorrencia => CaseTipo.resultado,
    };
    Future<void> publicar(MarketingCase newCase) async {
      await NovoCaseModalLauncher.submitCaseFromMap(
        context: context,
        ref: ref,
        newCase: newCase,
      );
    }

    final topAction = _DrawCampoTesteButton(onPressed: _startCampoTeste);
    return switch (tipo) {
      CaseTipo.resultado => NovoResultadoCaseSheet(
        lat: lat,
        lng: lng,
        initialVisitContext: widget.visitContext,
        campoTeste: widget.campoTeste,
        onClose: widget.onClose,
        onPublicar: publicar,
        compactHeader: true,
        topAction: topAction,
      ),
      CaseTipo.antesDepois => NovoAntesDepoisCaseSheet(
        lat: lat,
        lng: lng,
        initialVisitContext: widget.visitContext,
        campoTeste: widget.campoTeste,
        onClose: widget.onClose,
        onPublicar: publicar,
        compactHeader: true,
        topAction: topAction,
      ),
      CaseTipo.avaliacao => NovoAntesDepoisCaseSheet(
        lat: lat,
        lng: lng,
        initialVisitContext: widget.visitContext,
        campoTeste: widget.campoTeste,
        onClose: widget.onClose,
        onPublicar: publicar,
        compactHeader: true,
        topAction: topAction,
      ),
    };
  }

  Widget _occurrenceForm({required double lat, required double lng}) {
    final guard = _occurrenceGuard ?? OccurrenceFormGuard();
    return OccurrenceCreationSheet(
      latitude: lat,
      longitude: lng,
      formGuard: guard,
      compactHeader: true,
      talhaoPrefill: occurrenceTalhaoPrefillFor(
        ref.read(drawingControllerProvider),
        LatLng(lat, lng),
      ),
      onCancel: () async {
        final canClose = await OccurrenceCloseCoordinator.confirmDiscardIfDirty(
          context,
          guard: guard,
        );
        if (!canClose || !mounted) return;
        clearOccurrenceDraft(ref, lat, lng);
        widget.onClose();
      },
      onConfirm: (data) async {
        if (!data.hasValidMapPin) {
          throw StateError(
            'Ponto do mapa inválido. Toque novamente no mapa para marcar a ocorrência.',
          );
        }
        final occurrenceId = await ref
            .read(occurrenceControllerProvider)
            .createOccurrence(
              type: data.type,
              description: data.description,
              clientId: data.clientId,
              photoPath: data.photoPath,
              lat: data.latitude,
              long: data.longitude,
              category: data.category,
              status: 'draft',
              cultivar: data.cultivar,
              dataPlantio: data.dataPlantio,
              estadioFenologico: data.estadioFenologico,
              tipoOcorrencia: data.tipoOcorrencia,
              amostraSolo: data.amostraSolo,
              recomendacoes: data.recomendacoes,
              recomendacaoAcao: data.recomendacaoAcao,
              recomendacaoDose: data.recomendacaoDose,
              recomendacaoQuando: data.recomendacaoQuando,
              metricasJson: data.metricasJson,
              nutrientesJson: data.nutrientesJson,
              categoriasJson: data.categoriasJson,
              notasCategoriasJson: data.notasCategoriasJson,
              fotosCategoriasJson: data.fotosCategoriasJson,
              dataEmergencia: data.dataEmergencia,
              sementesPorMetro: data.sementesPorMetro,
              estandePlantas: data.estandePlantas,
              avaliacaoPlantio: data.avaliacaoPlantio,
              objetivoPlantio: data.objetivoPlantio,
              dataValidacao: data.dataValidacao,
              avaliacaoEmergencia: data.avaliacaoEmergencia,
              dataFimPlantio: data.dataFimPlantio,
              cicloDias: data.cicloDias,
              cultura: data.cultura,
              safra: data.safra,
              audioPath: data.audioPath,
              audioDurationSec: data.audioDurationSec,
              amostraCodigo: data.amostraCodigo,
              amostraColetor: data.amostraColetor,
              amostraTramite: data.amostraTramite,
              amostraLaudoTexto: data.amostraLaudoTexto,
              fieldId: data.fieldId,
            );
        await widget.onOccurrenceCreated?.call(occurrenceId);
        if (!mounted) return;
        clearOccurrenceDraft(ref, data.latitude, data.longitude);
        if (!mounted) return;
        await handleMapOccurrencePostCreate(
          context: context,
          data: data,
          onClose: widget.onClose,
        );
      },
    );
  }

  String _label(MapMarkKind kind) {
    return switch (kind) {
      MapMarkKind.resultado => 'Resultado',
      MapMarkKind.antesDepois => 'Avaliação',
      MapMarkKind.avaliacao => 'Avaliação',
      MapMarkKind.ocorrencia => 'Ocorrência',
    };
  }

  IconData _icon(MapMarkKind kind) {
    return switch (kind) {
      MapMarkKind.resultado => SFIcons.barChart,
      MapMarkKind.antesDepois => SFIcons.beforeAfter,
      MapMarkKind.avaliacao => SFIcons.science,
      MapMarkKind.ocorrencia => SFIcons.warning,
    };
  }
}

/// Pílulas horizontais (estilo Mail): peek na borda + fade quando há mais conteúdo.
class _DrawCampoTesteButton extends StatelessWidget {
  const _DrawCampoTesteButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return PressableScale(
      child: DecoratedBox(
        // Cor e sombra juntas: separadas, a sombra aparecia dentro do botão.
        decoration: BoxDecoration(
          color: v.cardBackground,
          borderRadius: BorderRadius.circular(v.cardRadius),
          border: Border.all(color: v.cardBorder),
          boxShadow: v.cardShadows,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('desenhar_campo_teste_btn'),
            onTap: () {
              HapticFeedback.lightImpact();
              onPressed();
            },
            borderRadius: BorderRadius.circular(v.cardRadius),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                children: [
                  Icon(SFIcons.science, color: v.accent, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Desenhar campo de teste',
                      style: TextStyle(
                        color: v.titleColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: v.subtitleColor, size: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _kToggleShadowRoom = 10.0;

class _MarkKindToggleBar extends StatefulWidget {
  final MapMarkKind? selected;
  final String Function(MapMarkKind) labelFor;
  final IconData Function(MapMarkKind) iconFor;
  final ValueChanged<MapMarkKind> onSelected;

  const _MarkKindToggleBar({
    required this.selected,
    required this.labelFor,
    required this.iconFor,
    required this.onSelected,
  });

  @override
  State<_MarkKindToggleBar> createState() => _MarkKindToggleBarState();
}

class _MarkKindToggleBarState extends State<_MarkKindToggleBar> {
  final ScrollController _scrollController = ScrollController();
  bool _showLeftFade = false;
  bool _showRightFade = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncEdgeFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdgeFades());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _syncEdgeFades() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final maxExtent = position.maxScrollExtent;
    final pixels = position.pixels;
    final showLeft = pixels > 6;
    final showRight = maxExtent > 6 && pixels < maxExtent - 6;
    if (showLeft == _showLeftFade && showRight == _showRightFade) return;
    setState(() {
      _showLeftFade = showLeft;
      _showRightFade = showRight;
    });
  }

  Color _sheetFadeColor() {
    return SoloForteSheetVisuals.of(context).sheetBackground;
  }

  @override
  Widget build(BuildContext context) {
    final fadeColor = _sheetFadeColor();
    return Semantics(
      label:
          'Ações para marcar no ponto. Deslize horizontalmente para ver todas.',
      child: Padding(
        padding: const EdgeInsets.only(left: 16),
        child: SizedBox(
          // 40 da pílula + respiro para a sombra não ser cortada.
          height: 40 + _kToggleShadowRoom * 2,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              ListView.separated(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(
                  0,
                  _kToggleShadowRoom,
                  12,
                  _kToggleShadowRoom,
                ),
                clipBehavior: Clip.hardEdge,
                itemCount: _visibleMarkKinds.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final kind = _visibleMarkKinds[index];
                  return _MarkToggleSegment(
                    label: widget.labelFor(kind),
                    icon: widget.iconFor(kind),
                    isSelected: widget.selected == kind,
                    onTap: () => widget.onSelected(kind),
                  );
                },
              ),
              if (_showLeftFade)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 28,
                  child: IgnorePointer(
                    child: _MarkScrollEdgeFade(
                      color: fadeColor,
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                ),
              if (_showRightFade)
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  width: 40,
                  child: IgnorePointer(
                    child: _MarkScrollEdgeFade(
                      color: fadeColor,
                      alignment: Alignment.centerRight,
                      showChevron: true,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarkScrollEdgeFade extends StatelessWidget {
  final Color color;
  final Alignment alignment;
  final bool showChevron;

  const _MarkScrollEdgeFade({
    required this.color,
    required this.alignment,
    this.showChevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final begin = alignment == Alignment.centerLeft
        ? Alignment.centerLeft
        : Alignment.centerRight;
    final end = alignment == Alignment.centerLeft
        ? Alignment.centerRight
        : Alignment.centerLeft;
    final chevronColor = SoloForteSheetVisuals.of(context).subtitleColor;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: begin,
          end: end,
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
      child: showChevron
          ? Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: chevronColor,
                ),
              ),
            )
          : null,
    );
  }
}

class _MarkToggleSegment extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _MarkToggleSegment({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final selectedBg = v.ctaBackground;
    final idleBg = v.cardBackground;
    final idleBorder = v.cardBorder;
    final idleLabel = v.titleColor;
    final selectedLabel = v.ctaText;

    return PressableScale(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? selectedBg : idleBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? selectedBg : idleBorder,
              width: 0.5,
            ),
            boxShadow: isSelected ? v.ctaShadows : v.cardShadows,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isSelected ? selectedLabel : idleLabel,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? selectedLabel : idleLabel,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
