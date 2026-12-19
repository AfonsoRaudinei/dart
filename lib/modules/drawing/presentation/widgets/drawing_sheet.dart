import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:soloforte_app/core/ui/field_feedback.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../coordinators/drawing_close_coordinator.dart';
import '../controllers/drawing_controller.dart';
import '../../domain/models/campo_test_photo_draft.dart';
import '../../domain/models/drawing_models.dart';
import '../../domain/models/gps_walk_session.dart';
import '../../domain/drawing_state.dart';
import '../../domain/drawing_feature_actions_mode.dart';
import '../../domain/repositories/i_clients_repository.dart';
import '../drawing_compact_selection_actions.dart';
import '../providers/drawing_compact_ui_provider.dart';
import 'package:soloforte_app/core/access/producer_create_context_resolver.dart';
import 'package:soloforte_app/core/contracts/i_producer_property_gateway_provider.dart';
import 'package:soloforte_app/core/session/session_controller.dart';
import 'package:soloforte_app/core/session/session_models.dart';
import 'package:soloforte_app/core/session/user_role.dart';
import '../providers/drawing_client_provider.dart';
import '../providers/gps_walk_providers.dart';
import '../providers/drawing_export_provider.dart';
import '../../../../core/constants/layout_constants.dart';
import '../../../../core/ui/sheets/soloforte_sheet.dart';
import '../../../../core/utils/share_position.dart';
import 'components/drawing_tool_selector.dart';
import 'components/drawing_actions_bar.dart';
import 'drawing_hierarchy_search_field.dart';
import 'drawing_info_edit_sheet.dart';
import 'drawing_delete_undo_snackbar.dart';
import 'drawing_review_metrics_panel.dart';
import 'teste_execucao_sheet.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import 'package:soloforte_app/core/domain/talhao_condicao.dart';
import 'gps_walk_controls_overlay.dart';
import '../../../../core/ui/sheets/sheet_close_button.dart';
import '../../../../core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:soloforte_app/core/ui/keyboard_dismiss.dart';
part 'drawing_sheet_builders_a.dart';
part 'drawing_sheet_builders_b.dart';
part 'drawing_sheet_widgets.dart';

// Responsabilidade: container/shell do sheet de desenho
// (layout, estado e ciclo de vida; não concentra os itens de ferramenta).
// Os itens de ferramenta ficam em:
// lib/modules/drawing/presentation/widgets/components/drawing_tool_selector.dart

typedef DrawingSheetSavedCallback =
    void Function(
      DrawingFeature? savedFeature, {
      CampoTestPhotoDraft? campoTestPhoto,
    });

const _kDefaultTalhaoSketchName = 'Talhão Novo';
const _kDefaultTesteSketchName = 'Teste';

String _defaultNomeForSketch(DrawingController controller) {
  if (controller.isSketchingTest ||
      controller.pendingDrawingType == DrawingType.teste) {
    return _kDefaultTesteSketchName;
  }
  return _kDefaultTalhaoSketchName;
}

class DrawingSheet extends ConsumerStatefulWidget {
  final DrawingController controller;
  final ScrollController? scrollController;
  final ValueChanged<DrawingFeature>? onFocusFeature;
  final VoidCallback? onGpsMeasureStarted;
  final VoidCallback? onAreaVisitada;
  final DrawingSheetSavedCallback? onSaved;
  final VoidCallback? onClose;

  /// Recolhe o chrome do host sem cancelar [DrawingState.editing] (fluxo 1A).
  final VoidCallback? onCollapseWhileEditing;

  /// Produtor: o cliente da folha é só a propriedade própria.
  /// Ignora pré-seleção de outra conta (sessão anterior ou `/map?clienteId=`).
  final bool forceOwnPropertyClient;

  const DrawingSheet({
    super.key,
    required this.controller,
    this.scrollController,
    this.onFocusFeature,
    this.onGpsMeasureStarted,
    this.onAreaVisitada,
    this.onSaved,
    this.onClose,
    this.onCollapseWhileEditing,
    this.forceOwnPropertyClient = false,
  });

  @override
  ConsumerState<DrawingSheet> createState() => _DrawingSheetState();
}

class _DrawingSheetState extends ConsumerState<DrawingSheet> {
  /// Ponte para os builders em `part` files: `setState` é @protected e o
  /// analyzer não reconhece extensões como "dentro" da State.
  void _rebuild(VoidCallback fn) => setState(fn);

  String? _selectedToolKey;
  bool _isSaving = false;
  bool _isEditingMetadata = false;

  // 🆕 ESTADO LOCAL PARA REVISÃO COMPLETA
  final _formKey = GlobalKey<FormState>();

  // Hierarquia: Cliente -> Fazenda -> Talhão
  Client? _selectedClient;
  Farm? _selectedFarm;

  String _clientQuery = '';
  String _farmQuery = '';
  final _clientSearchController = TextEditingController();
  final _farmSearchController = TextEditingController();

  /// Cliente da propriedade própria, resolvido quando [forceOwnPropertyClient].
  String? _ownPropertyClientId;
  String? _ownPropertyClientName;

  /// Papel real da sessão: produtor desenha como cliente e não carrega a
  /// lista de clientes; papel desconhecido preserva o comportamento de
  /// consultor (padrão histórico desta sheet).
  bool get _isConsultant {
    final session = ref.read(sessionControllerProvider);
    String? role;
    if (session is SessionAuthenticated) {
      role = session.user.userMetadata?['role']?.toString();
    }
    return !role.toUserRole().isProdutor;
  }

  final _nomeController = TextEditingController();
  final _descricaoController = TextEditingController();

  bool get _isCampoTestReview =>
      widget.controller.isSketchingTest ||
      widget.controller.pendingDrawingType == DrawingType.teste;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.forceOwnPropertyClient) {
        _bindOwnPropertyClient();
      } else {
        // Auto-load clients via DrawingClientNotifier (ADR-019)
        if (_isConsultant) {
          ref.read(drawingClientProvider.notifier).loadClients();
        }
        // Sincronizar pré-seleção inicial
        _syncPreSelectedContext(ref.read(drawingClientProvider));
      }
      _drainCompactOpenMetadataIfNeeded();
    });

    _nomeController.text = _defaultNomeForSketch(widget.controller);
    _nomeController.addListener(_onNomeChanged);
    widget.controller.addListener(_onDrawingControllerChanged);
  }

  String _lastNome = '';

  /// Reavalia o estado do botão SALVAR quando o nome muda.
  void _onNomeChanged() {
    final trimmed = _nomeController.text.trim();
    if (!mounted || (trimmed.isEmpty) == (_lastNome.isEmpty)) {
      _lastNome = trimmed;
      return;
    }
    _lastNome = trimmed;
    setState(() {});
  }

  void _onDrawingControllerChanged() {
    if (!mounted) return;
    final controller = widget.controller;
    if (controller.currentState != DrawingState.reviewing) return;
    final trimmed = _nomeController.text.trim();
    if (trimmed != _kDefaultTalhaoSketchName) return;
    if (!controller.isSketchingTest &&
        controller.pendingDrawingType != DrawingType.teste) {
      return;
    }
    _nomeController.text = _kDefaultTesteSketchName;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onDrawingControllerChanged);
    _nomeController.removeListener(_onNomeChanged);
    _nomeController.dispose();
    _descricaoController.dispose();
    _clientSearchController.dispose();
    _farmSearchController.dispose();
    super.dispose();
  }

  void _drainCompactOpenMetadataIfNeeded() {
    if (!mounted) return;
    if (!ref.read(drawingCompactOpenMetadataProvider)) return;
    ref.read(drawingCompactOpenMetadataProvider.notifier).state = false;
    setState(() => _isEditingMetadata = true);
  }

  /// Produtor: limpa pré-seleção estrangeira antes do primeiro frame útil
  /// e trava o cliente na propriedade própria. Não pré-seleciona fazenda.
  Future<void> _bindOwnPropertyClient() async {
    if (!mounted) return;
    ref.read(drawingClientProvider.notifier).clearSessionContext();
    final summary = await ProducerCreateContextResolver.asClientSummary(
      ref.read(producerPropertyGatewayProvider),
    );
    if (!mounted || !widget.forceOwnPropertyClient) return;
    if (summary == null) {
      _ownPropertyClientId = null;
      _ownPropertyClientName = null;
      return;
    }
    _ownPropertyClientId = summary.id;
    _ownPropertyClientName = summary.name;
    ref
        .read(drawingClientProvider.notifier)
        .setClienteAtivo(summary.id, clientName: summary.name);
  }

  /// Reaplica o cliente próprio se um `/map?clienteId=` de outra conta
  /// regravar a pré-seleção por cima.
  void _keepOwnPropertyClient(DrawingClientState next) {
    final ownId = _ownPropertyClientId;
    final ownName = _ownPropertyClientName;
    if (ownId == null || !mounted) return;
    if (next.preSelectedClientId != ownId) {
      ref
          .read(drawingClientProvider.notifier)
          .setClienteAtivo(ownId, clientName: ownName);
      return;
    }
    if (ownName == null || ownName.isEmpty) return;
    final already =
        _selectedClient?.id == ownId &&
        _selectedClient?.name == ownName &&
        _selectedFarm == null;
    if (already) return;
    setState(() {
      _selectedClient = Client(id: ownId, name: ownName);
      _selectedFarm = null;
    });
  }

  /// Aplica pré-seleção de cliente/fazenda proveniente do fluxo Map-First.
  /// Chamado via ref.listen e no postFrameCallback inicial.
  void _syncPreSelectedContext(DrawingClientState clientState) {
    final preClientId = clientState.preSelectedClientId;
    if (preClientId == null || !mounted) return;
    // O consultor já escolheu outro cliente à mão: a pré-seleção antiga não
    // pode sobrescrever cliente/fazenda (causa da fazenda "presa").
    final current = _selectedClient;
    if (current != null && current.id != preClientId) return;

    Client? nextClient = _selectedClient;
    final clientMatches = clientState.clients.where((c) => c.id == preClientId);
    if (clientMatches.isNotEmpty) {
      nextClient = clientMatches.first;
    } else if (_selectedClient == null &&
        clientState.preSelectedClientName != null) {
      nextClient = Client(
        id: preClientId,
        name: clientState.preSelectedClientName!,
      );
    }

    Farm? nextFarm = _selectedFarm;
    final preFarmId = clientState.preSelectedFarmId;
    if (preFarmId != null) {
      final farmMatches = clientState.farms.where((f) => f.id == preFarmId);
      if (farmMatches.isNotEmpty) {
        nextFarm = farmMatches.first;
      } else if ((_selectedFarm == null || _selectedFarm!.id != preFarmId) &&
          clientState.preSelectedFarmName != null) {
        nextFarm = Farm(
          id: preFarmId,
          clientId: preClientId,
          name: clientState.preSelectedFarmName!,
          city: '',
          state: '',
        );
      }
    }

    final shouldUpdateClient =
        nextClient != null && nextClient != _selectedClient;
    final shouldUpdateFarm =
        preFarmId != null && nextFarm != null && nextFarm != _selectedFarm;

    if (shouldUpdateClient || shouldUpdateFarm) {
      setState(() {
        if (shouldUpdateClient) {
          _selectedClient = nextClient;
        }
        if (shouldUpdateFarm) {
          _selectedFarm = nextFarm;
        }
      });
    }
  }

  double _parseArea(String value) {
    return double.tryParse(value.replaceAll(',', '.').trim()) ?? 0;
  }

  Future<void> _requestClose(
    DrawingCloseIntent intent, {
    bool preferSavedCallback = false,
    DrawingFeature? savedFeature,
    CampoTestPhotoDraft? campoTestPhoto,
  }) async {
    // 1A: X / dismiss durante edição só recolhe o sheet — não cancela vértices.
    if (intent == DrawingCloseIntent.dismissSheet &&
        widget.controller.currentState == DrawingState.editing) {
      SoloforteKeyboardDismiss.dismiss();
      widget.onCollapseWhileEditing?.call();
      return;
    }

    final decision = await DrawingCloseCoordinator.handle(
      context,
      controller: widget.controller,
      intent: intent,
    );
    if (!mounted || !decision.shouldCloseSheet) return;
    SoloforteKeyboardDismiss.dismiss();
    _emitCloseCallback(
      preferSavedCallback: preferSavedCallback,
      savedFeature: savedFeature,
      campoTestPhoto: campoTestPhoto,
    );
  }

  void _emitCloseCallback({
    bool preferSavedCallback = false,
    DrawingFeature? savedFeature,
    CampoTestPhotoDraft? campoTestPhoto,
  }) {
    if (preferSavedCallback && widget.onSaved != null) {
      widget.onSaved!.call(savedFeature, campoTestPhoto: campoTestPhoto);
      return;
    }
    if (widget.onClose != null) {
      widget.onClose!.call();
      return;
    }
    widget.onSaved?.call(null);
  }

  Future<void> _handleClosePressed() async {
    await _requestClose(DrawingCloseIntent.dismissSheet);
  }

  void _popLocalDialog(BuildContext context, [Object? result]) {
    SoloforteKeyboardDismiss.dismiss();
    final navigator = Navigator.of(context, rootNavigator: false);
    if (result != null) {
      navigator.pop(result);
    } else {
      navigator.pop();
    }
  }

  void _onToolSelected(String key) {
    if (key == 'import') {
      widget.controller.pickImportFile();
      setState(() {
        _selectedToolKey = null; // No visual toggle for import, it changes mode
      });
      return;
    }

    if (key == 'area_visitada') {
      widget.onAreaVisitada?.call();
      _requestClose(DrawingCloseIntent.dismissSheet);
      return;
    }

    // GPS Walk Mode — tratamento especial via GpsWalkController (não via selectTool)
    if (key == 'gps') {
      final bool isActive = _selectedToolKey == 'gps';
      if (isActive) {
        // Toggle OFF: cancela sessão GPS Walk ativa
        ref.read(gpsWalkProvider.notifier).cancel();
        setState(() => _selectedToolKey = null);
      } else {
        // Toggle ON: ativa GPS Walk em estado idle (NÃO inicia GPS stream ainda)
        setState(() => _selectedToolKey = 'gps');
        ref.read(gpsWalkProvider.notifier).activate();
        // Registra listener para sincronizar métricas quando gpsVertices muda
        _setupGpsVerticesListener();
      }
      return;
    }

    // Toggle: se já está selecionado, desativa
    final bool shouldActivate = _selectedToolKey != key;

    setState(() {
      _selectedToolKey = shouldActivate ? key : null;
    });

    // 🔧 FIX CRÍTICO: Notificar o controller para ativar/desativar a ferramenta
    if (shouldActivate) {
      widget.controller.selectTool(key);
      if (key == 'polygon' ||
          key == 'freehand' ||
          key == 'pivot' ||
          key == 'teste') {
        _requestClose(DrawingCloseIntent.dismissSheetPreserveArmed);
      }
    } else {
      widget.controller.selectTool('none'); // Desativa ferramenta
    }
  }

  /// Registra listener para sincronizar pontos GPS → GpsWalkController.
  ///
  /// Chamado uma vez ao ativar GPS Walk. O listener atualiza métricas
  /// no GpsWalkController sempre que novos vértices GPS são coletados.
  void _setupGpsVerticesListener() {
    // A sincronização ocorre no build() via ListenableBuilder.
    // Este método existe apenas para compatibilidade semântica.
  }

  /*
  Widget _buildSyncBadge(SyncStatus status) {
  ...
  */

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.of(context).padding.bottom;

    // ADR-019: escuta mudancas de clientes para pre-selecao Map-First
    ref.listen<DrawingClientState>(drawingClientProvider, (_, next) {
      if (widget.forceOwnPropertyClient) {
        _keepOwnPropertyClient(next);
        return;
      }
      _syncPreSelectedContext(next);
    });

    // ── GPS Walk: resetar seleção quando sessão é cancelada/finalizada ───────
    ref.listen<GpsWalkSession?>(gpsWalkProvider, (prev, next) {
      if (prev != null && next == null && _selectedToolKey == 'gps') {
        setState(() => _selectedToolKey = null);
      }
      if (prev?.status == GpsWalkStatus.idle &&
          next?.status == GpsWalkStatus.measuring) {
        widget.onGpsMeasureStarted?.call();
      }
    });

    ref.listen<ExportState>(drawingExportProvider, (_, next) {
      if (!mounted) return;
      if (next is ExportSuccess) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Exportado: ${next.fileName}')));
        ref.read(drawingExportProvider.notifier).reset();
      } else if (next is ExportError) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(next.message)));
        ref.read(drawingExportProvider.notifier).reset();
      }
    });

    ref.listen<bool>(drawingCompactOpenMetadataProvider, (previous, next) {
      if (!next) return;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _drainCompactOpenMetadataIfNeeded(),
      );
    });

    // NOTA ARQUITETURAL: O handle (pílula de drag) é renderizado pelo
    // componente pai (lib/ui/screens/private_map_sheets.dart / MapBottomSheet).
    // Este widget não inclui handle próprio.
    // Tema Azul: fundo transparente — herda prata do host do sheet de desenho
    // (MapBottomSheet). Evita painel escuro aninhado fora do padrão iOS.
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    final sheetBg = isIos ? Colors.transparent : v.sheetBackground;
    final sheetRadius = isIos ? 0.0 : v.sheetRadius;

    return Container(
      key: const Key('drawing_sheet_root'),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(sheetRadius)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hasBoundedHeight = constraints.maxHeight.isFinite;
          final scrollArea = SoloforteKeyboardDismiss(
            child: SingleChildScrollView(
              controller: widget.scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(),
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  // ── GPS Walk: sincronizar métricas a cada novo vértice GPS ────
                  final gpsSession = ref.watch(gpsWalkProvider);
                  if (gpsSession != null) {
                    // Sincroniza pontos do DrawingController → GpsWalkNotifier
                    final pts = widget.controller.gpsVertices;
                    if (pts.length != gpsSession.points.length) {
                      // Schedule post-frame para não chamar durante build
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        ref
                            .read(gpsWalkProvider.notifier)
                            .syncFromController(pts);
                      });
                    }
                    return const GpsWalkControlsOverlay();
                  }

                  final content = Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Always calculate and show metrics if available
                      _buildMetricsPanel(context),

                      if (widget.controller.errorMessage != null)
                        _buildErrorState(context)
                      // 🆕 Modo de revisão: Formulário após desenhar
                      else if (widget.controller.currentState ==
                          DrawingState.reviewing)
                        _buildReviewingMode(context)
                      else if (widget.controller.interactionMode ==
                          DrawingInteraction.importing)
                        _buildImportingMode(context)
                      else if (widget.controller.interactionMode ==
                          DrawingInteraction.importPreview)
                        _buildImportPreviewMode(context)
                      else if (widget.controller.interactionMode ==
                          DrawingInteraction.unionSelection)
                        _buildUnionMode(context)
                      else if (widget.controller.interactionMode ==
                          DrawingInteraction.differenceSelection)
                        _buildDifferenceMode(context) // Replaces cut
                      else if (widget.controller.interactionMode ==
                          DrawingInteraction.intersectionSelection)
                        _buildIntersectionMode(context)
                      else if (widget.controller.interactionMode ==
                          DrawingInteraction.editing)
                        _buildEditingMode(context)
                      else if (widget.controller.selectedFeature != null)
                        _buildSelectedMode(context)
                      else
                        _buildToolsGrid(context),
                    ],
                  );
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: _showsSelectedStickyFooter
                          ? 24
                          : kFabSafeArea + safeBottom + 40,
                    ),
                    child: content,
                  );
                },
              ),
            ),
          );

          return Column(
            mainAxisSize: hasBoundedHeight
                ? MainAxisSize.max
                : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 4. Cabeçalho Fixo (Fonte Única)
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => _SheetHeader(
                  title: _headerTitle,
                  onBack: _isEditingMetadata
                      ? () => setState(() => _isEditingMetadata = false)
                      : null,
                  onClose: _handleClosePressed,
                ),
              ),

              // Conteúdo Dinâmico
              if (hasBoundedHeight) Flexible(child: scrollArea) else scrollArea,
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) {
                  if (!_showsSelectedStickyFooter) {
                    return const SizedBox.shrink();
                  }
                  return _SelectedModeFooter(
                    safeBottom: safeBottom,
                    onExit: () =>
                        _requestClose(DrawingCloseIntent.dismissSheet),
                    onEdit: () {
                      HapticFeedback.lightImpact();
                      widget.controller.startEditMode();
                    },
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  String get _headerTitle {
    if (_isEditingMetadata) return 'Dados do talhão';
    if (widget.controller.currentState == DrawingState.reviewing) {
      return _isCampoTestReview ? 'Salvar teste' : 'Salvar talhão';
    }
    // Lista de ferramentas (Polígono, Livre…) é autoexplicativa: sem título.
    return '';
  }

  bool get _showsSelectedStickyFooter =>
      widget.controller.selectedFeature != null &&
      widget.controller.featureActionsMode == DrawingFeatureActionsMode.full &&
      !_isEditingMetadata &&
      widget.controller.interactionMode != DrawingInteraction.editing &&
      widget.controller.currentState == DrawingState.selected;

  /// Cliente efetivo na revisão: escolha manual ou pré-seleção Map-First.
  String? _effectiveReviewClientId(DrawingClientState clientState) {
    return _selectedClient?.id ?? clientState.preSelectedClientId;
  }

  bool _hasEffectiveReviewClient(DrawingClientState clientState) {
    return _effectiveReviewClientId(clientState) != null;
  }

  bool _isReviewFarmOk(DrawingClientState clientState) {
    if (_selectedFarm != null) return true;
    final clientId = _effectiveReviewClientId(clientState);
    if (clientId == null) return false;
    return clientState.preSelectedFarmId != null &&
        clientState.preSelectedClientId == clientId;
  }

  ({String? fazendaId, String? grupo}) _reviewSubmitFarm(
    DrawingClientState clientState,
  ) {
    if (_selectedFarm != null) {
      return (fazendaId: _selectedFarm!.id, grupo: _selectedFarm!.name);
    }
    final clientId = _effectiveReviewClientId(clientState);
    if (clientId != null &&
        clientState.preSelectedFarmId != null &&
        clientState.preSelectedClientId == clientId) {
      return (
        fazendaId: clientState.preSelectedFarmId,
        grupo: clientState.preSelectedFarmName,
      );
    }
    return (fazendaId: null, grupo: null);
  }

  Future<void> _submitReview() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    final geometry = widget.controller.liveGeometry;
    if (geometry == null) return;

    final clientState = ref.read(drawingClientProvider);
    final clientId = _effectiveReviewClientId(clientState);
    if (clientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione o Cliente primeiro')),
      );
      return;
    }
    final submitFarm = _reviewSubmitFarm(clientState);

    setState(() => _isSaving = true);
    final List<DrawingFeature> savedFeatures;
    final pendingTipo = widget.controller.pendingDrawingType;
    try {
      savedFeatures = await widget.controller.addFeaturesFromGeometry(
        geometry: geometry,
        nome: _nomeController.text.trim(),
        tipo: pendingTipo,
        origem:
            widget.controller.pendingImportOrigin ??
            DrawingOrigin.desenho_manual,
        autorId: 'current_user',
        autorTipo: widget.forceOwnPropertyClient || !_isConsultant
            ? AuthorType.cliente
            : AuthorType.consultor,
        subtipo: widget.controller.pendingDrawingSubtipo,
        raioMetros: widget.controller.pendingDrawingRaioMetros,
        clienteId: clientId,
        fazendaId: submitFarm.fazendaId,
        grupo: submitFarm.grupo,
        // Teste grava azul claro. Talhão segue a condição (Bom por padrão).
        cor: pendingTipo == DrawingType.teste
            ? 0xFF8EBEFF
            : TalhaoCondicao.bom.argb,
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }

    if (!mounted) return;

    final duplicateNotice = widget.controller.takeDuplicateContourNotice();
    final skippedDuplicates = widget.controller
        .takeImportSkippedDuplicateLabels();
    if (skippedDuplicates.isNotEmpty) {
      final message = skippedDuplicates.length == 1
          ? '${skippedDuplicates.first}: esse contorno já está no mapa.'
          : 'Já no mapa (ignorados): ${skippedDuplicates.join(', ')}';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } else if (duplicateNotice != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(duplicateNotice)));
    }

    final saved = savedFeatures.isNotEmpty
        ? savedFeatures.first
        : widget.controller.selectedFeature;
    if (savedFeatures.isEmpty &&
        duplicateNotice == null &&
        skippedDuplicates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível salvar o talhão. Tente de novo.'),
        ),
      );
      return;
    }
    if (saved == null) return;
    if (pendingTipo == DrawingType.teste) {
      await showTesteExecucaoSheet(
        context: context,
        drawingId: saved.id,
        initialTalhao: _nomeController.text.trim(),
      );
      if (!mounted) return;
    }

    _resetReviewForm();
    await _requestClose(
      DrawingCloseIntent.completeSaveAndClose,
      preferSavedCallback: true,
      savedFeature: saved,
    );
  }
}
