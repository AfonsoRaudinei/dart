part of 'drawing_sheet.dart';

// Handlers NDVI/metadata/geometria compartilhados: drawing_compact_selection_actions.dart

extension _DrawingSheetBuildersB on _DrawingSheetState {
  Widget _buildSelectedMode(BuildContext context) {
    final feature = widget.controller.selectedFeature!;

    if (_isEditingMetadata) {
      return DrawingInfoEditSheet(
        feature: feature,
        controller: widget.controller,
        embedded: true,
        onCancel: () => _rebuild(() => _isEditingMetadata = false),
        onDelete: () {
          final deletedFeature = feature;
          widget.controller.deleteFeature(feature.id);
          _rebuild(() => _isEditingMetadata = false);
          widget.onSaved?.call(null);
          showDrawingDeleteUndoSnackBar(
            context: context,
            deletedFeature: deletedFeature,
            controller: widget.controller,
          );
        },
        onSaved: () {
          _rebuild(() => _isEditingMetadata = false);
          showFieldSuccess(context, 'Talhão salvo. Bom trabalho no campo!');
        },
      );
    }

    return DrawingActionsBar(
      selectedFeature: feature,
      actionsMode: widget.controller.featureActionsMode,
      onEditGeometry: widget.controller.startEditMode,
      onShowNdviMap: feature.id.isEmpty
          ? null
          : () {
              DrawingCompactSelectionActions.showNdviMap(
                ref,
                feature,
                onCollapseWhileEditing: widget.onCollapseWhileEditing,
              );
            },
      onEditMetadata: () => _rebuild(() => _isEditingMetadata = true),
      onUnion: widget.controller.startUnionMode,
      onDifference: widget.controller.startDifferenceMode,
      onIntersection: widget.controller.startIntersectionMode,
      onSplitPolygons: widget.controller.polygonPartCount(feature.geometry) > 1
          ? () async {
              final count = widget.controller.polygonPartCount(
                feature.geometry,
              );
              await widget.controller.splitSelectedFeature();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$count talhões separados com sucesso')),
              );
            }
          : null,
      onExport: () => _exportSelected(context, feature),
      onExportAll: () => _exportAll(context),
      onToggleMultiSelect: () {
        widget.controller.setMultiSelectEnabled(
          !widget.controller.isMultiSelectEnabled,
        );
      },
      onDuplicateSelected: () async {
        await widget.controller.duplicateSelectedFeatures();
      },
      onMoveSelected: () async {
        final delta = await _askMoveDelta(context);
        if (delta == null) return;
        await widget.controller.moveSelectedFeatures(
          deltaLat: delta.$1,
          deltaLng: delta.$2,
        );
      },
      onSelectByGroup: () async {
        final group = await _askGroupName(context, feature.properties.grupo);
        if (group == null || group.trim().isEmpty) return;
        widget.controller.selectByGroup(group);
      },
      onDeleteSelected: () {
        widget.controller.deleteSelectedFeatures();
        widget.onSaved?.call(null);
      },
      isMultiSelectEnabled: widget.controller.isMultiSelectEnabled,
      selectedCount: widget.controller.selectedFeatureIds.length,
      onDelete: () async {
        final deletedFeature = feature;
        widget.controller.deleteFeature(feature.id);
        widget.onSaved?.call(null);
        showDrawingDeleteUndoSnackBar(
          context: context,
          deletedFeature: deletedFeature,
          controller: widget.controller,
        );
      },
    );
  }

  Widget _buildEditingMode(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '✏️ Editando geometria',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: v.titleColor,
            ),
          ),
          const Divider(),
          if (widget.controller.hasSelfIntersection ||
              widget.controller.intersectionWarningMessage != null) ...[
            _buildSelfIntersectionWarning(),
            const SizedBox(height: 12),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Arraste os pontos para modificar a área.\nUse os controles laterais para salvar, desfazer, refazer ou cancelar.',
              textAlign: TextAlign.center,
              style: TextStyle(color: v.subtitleColor),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('drawing_edit_cancel_button'),
                  onPressed: () => _requestClose(
                    DrawingCloseIntent.cancelEditAndStaySelected,
                  ),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  key: const Key('drawing_edit_save_button'),
                  onPressed: () =>
                      _requestClose(DrawingCloseIntent.saveEditAndClose),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.themeAccent,
                  ),
                  child: const Text(
                    'Salvar e sair',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // FORMULÁRIO DE METADADOS (Climate FieldView Style - Hierárquico)
  Widget _buildReviewingMode(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final area = widget.controller.liveAreaHa;
    final perimeter = widget.controller.livePerimeterKm;
    final detectedParts = widget.controller.polygonPartCount(
      widget.controller.liveGeometry,
    );
    final isMultiPartSave = detectedParts > 1;
    final f = NumberFormat("#,##0.00", "pt_BR");
    final isIos = v.isIos;
    final sectionLabelStyle = TextStyle(
      color: isIos ? v.titleColor : v.sectionLabel,
      fontSize: v.sectionFontSize,
      fontWeight: v.sectionWeight,
    );
    final muted = isIos ? v.subtitleColor : v.sectionLabel;
    final panelBg = v.cardBackground;
    final panelBorder = v.cardBorder;
    final inputText = v.titleColor;
    final inputHint = v.subtitleColor;
    final inputFill = v.cardBackground;
    final focusBorder = v.accent;
    final isCampoTest = _isCampoTestReview;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.controller.hasSelfIntersection ||
                widget.controller.intersectionWarningMessage != null) ...[
              _buildSelfIntersectionWarning(),
              const SizedBox(height: 12),
            ],
            if (isMultiPartSave)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '$detectedParts talhões detectados. Serão salvos separadamente '
                  'a partir do prefixo abaixo.',
                  style: TextStyle(fontSize: 13.5, color: muted),
                ),
              ),

            DrawingReviewMetricsPanel(
              areaLabel: '${f.format(area)} ha',
              perimeterLabel: '${f.format(perimeter)} km',
              isIos: isIos,
              panelBg: panelBg,
              panelBorder: panelBorder,
            ),
            const SizedBox(height: 24),

            Text('Cliente', style: sectionLabelStyle),
            const SizedBox(height: 8),
            _buildClientField(),
            const SizedBox(height: 16),

            Text('Fazenda / Grupo', style: sectionLabelStyle),
            const SizedBox(height: 8),
            _buildFarmFieldWithHint(muted),
            const SizedBox(height: 16),

            Text(
              isMultiPartSave
                  ? 'Prefixo do talhão'
                  : (isCampoTest ? 'Nome do teste' : 'Nome do Talhão'),
              style: sectionLabelStyle,
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nomeController,
              style: TextStyle(color: inputText),
              scrollPadding: const EdgeInsets.only(bottom: 80),
              decoration: InputDecoration(
                hintText: isMultiPartSave ? 'Ex: Talhão' : 'Ex: Talhão Norte',
                hintStyle: TextStyle(color: inputHint),
                filled: true,
                fillColor: inputFill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: isIos
                      ? BorderSide(color: v.cardBorder)
                      : BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: isIos
                      ? BorderSide(color: v.cardBorder)
                      : BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: focusBorder),
                ),
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Informe o nome' : null,
            ),
            const SizedBox(height: 24),

            // Actions Buttons. Recuo à direita: o FAB global fica ali e
            // cobria o SALVAR.
            Padding(
              padding: const EdgeInsets.only(right: kFabSafeArea - 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('drawing_review_cancel_cta'),
                      onPressed: () {
                        _resetReviewForm();
                        _requestClose(
                          DrawingCloseIntent.cancelFlowAndClose,
                          preferSavedCallback: true,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: v.ghostText,
                        side: BorderSide(color: v.ghostBorder),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: const Text(
                        'CANCELAR',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('drawing_review_save_cta_bottom'),
                      onPressed: (_isSaving || !_canSubmitReview)
                          ? null
                          : _submitReview,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isIos ? v.ctaBackground : v.accent,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: v.cardBorder,
                        disabledForegroundColor: v.subtitleColor,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: Text(
                        _isSaving ? 'SALVANDO...' : 'SALVAR',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: kFabSafeArea + MediaQuery.of(context).padding.bottom + 16,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelfIntersectionWarning() {
    final message =
        widget.controller.intersectionWarningMessage ??
        'Linhas se cruzam. Salve e edite os vértices depois.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.orange,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.orange, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateFarmDialog() {
    final nameController = TextEditingController();
    final cityController = TextEditingController(
      text: _selectedClient?.city ?? '',
    );
    final stateController = TextEditingController(
      text: _selectedClient?.state ?? '',
    );
    final areaController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nova Fazenda'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Nome da Fazenda'),
              autofocus: true,
            ),
            TextField(
              controller: cityController,
              decoration: const InputDecoration(labelText: 'Município'),
            ),
            TextField(
              controller: stateController,
              decoration: const InputDecoration(labelText: 'UF'),
            ),
            TextField(
              controller: areaController,
              decoration: const InputDecoration(labelText: 'Área total (ha)'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _popLocalDialog(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty) return;

              final clientId = _effectiveReviewClientId(
                ref.read(drawingClientProvider),
              );
              if (clientId == null) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Selecione o Cliente primeiro'),
                    ),
                  );
                }
                return;
              }
              final newFarm = await ref
                  .read(drawingClientProvider.notifier)
                  .createFarm(
                    nameController.text.trim(),
                    clientId,
                    cityController.text.trim(),
                    stateController.text.trim().toUpperCase(),
                    _parseArea(areaController.text),
                  );
              if (newFarm != null && mounted) {
                _rebuild(() => _selectedFarm = newFarm);
              }
              if (context.mounted) {
                _popLocalDialog(context);
              }
            },
            child: const Text('Criar'),
          ),
        ],
      ),
    ).whenComplete(() {
      SoloforteKeyboardDismiss.dismiss();
      nameController.dispose();
      cityController.dispose();
      stateController.dispose();
      areaController.dispose();
    });
  }

  Widget _buildClientField() {
    final v = SoloForteSheetVisuals.of(context);
    final clientState = ref.watch(drawingClientProvider);
    final inputText = v.titleColor;
    final inputHint = v.subtitleColor;

    final preClientId = clientState.preSelectedClientId;
    if (preClientId != null &&
        (_selectedClient == null || _selectedClient!.id == preClientId)) {
      final name =
          _selectedClient?.name ??
          clientState.preSelectedClientName ??
          'Cliente selecionado';
      return InputDecorator(
        decoration: _sheetFieldDecoration(
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!widget.forceOwnPropertyClient)
                TextButton(
                  key: const Key('drawing_review_change_client'),
                  onPressed: _unlockPreSelection,
                  child: const Text('Trocar'),
                ),
              Icon(Icons.lock_outline, size: 18, color: inputHint),
              const SizedBox(width: 12),
            ],
          ),
        ),
        child: Text(name, style: TextStyle(color: inputText)),
      );
    }

    return DrawingClientSearchField(
      visuals: v,
      clients: clientState.clients,
      searchController: _clientSearchController,
      query: _clientQuery,
      selectedClient: _selectedClient,
      isLoading: clientState.isLoadingClients,
      onQueryChanged: (value) => _rebuild(() => _clientQuery = value),
      onSelectClient: (client) {
        _onClientChosen(client);
      },
      onClearSelection: _clearClientSelection,
      clearable: true,
      validator: (value) => value == null ? 'Selecione um cliente' : null,
    );
  }

  Widget _buildFarmFieldWithHint(Color muted) {
    final clientState = ref.watch(drawingClientProvider);
    final showFarmHint =
        _hasEffectiveReviewClient(clientState) &&
        _nomeController.text.trim().isNotEmpty &&
        !_isReviewFarmOk(clientState);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFarmField(),
        if (showFarmHint) ...[
          const SizedBox(height: 6),
          Text(
            'Escolha uma fazenda ou grupo para liberar o Salvar.',
            style: TextStyle(fontSize: 13, color: muted),
          ),
        ],
      ],
    );
  }

  Widget _buildFarmField() {
    final v = SoloForteSheetVisuals.of(context);
    final clientState = ref.watch(drawingClientProvider);
    final inputText = v.titleColor;
    final inputHint = v.subtitleColor;
    final effectiveClientId = _effectiveReviewClientId(clientState);

    final lockedFarm =
        clientState.preSelectedFarmId != null &&
        clientState.preSelectedClientId == effectiveClientId;
    if (lockedFarm) {
      final name =
          _selectedFarm?.name ??
          clientState.preSelectedFarmName ??
          'Fazenda selecionada';
      return InputDecorator(
        decoration: _sheetFieldDecoration(
          suffixIcon: Icon(Icons.lock_outline, size: 18, color: inputHint),
        ),
        child: Text(name, style: TextStyle(color: inputText)),
      );
    }

    return DrawingFarmSearchField(
      visuals: v,
      farms: _farmsOfSelectedClient(clientState),
      searchController: _farmSearchController,
      query: _farmQuery,
      selectedFarm: _selectedFarm,
      clientSelected: effectiveClientId != null,
      isLoading: clientState.isLoadingFarms,
      onQueryChanged: (value) => _rebuild(() => _farmQuery = value),
      onSelectFarm: (farm) {
        SoloforteKeyboardDismiss.dismiss();
        _farmSearchController.clear();
        _rebuild(() {
          _selectedFarm = farm;
          _farmQuery = '';
        });
      },
      clearable: true,
      onClearSelection: () => _rebuild(() {
        _selectedFarm = null;
        _farmQuery = '';
        _farmSearchController.clear();
      }),
      onNewFarm: () {
        if (effectiveClientId == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Selecione o Cliente primeiro')),
          );
          return;
        }
        _showCreateFarmDialog();
      },
      validator: (value) => value == null && _selectedFarm == null
          ? 'Selecione uma fazenda'
          : null,
    );
  }

  /// Salvar exige cliente + fazenda/grupo + nome.
  bool get _canSubmitReview {
    final ds = ref.read(drawingClientProvider);
    if (!_hasEffectiveReviewClient(ds)) return false;
    return _isReviewFarmOk(ds) && _nomeController.text.trim().isNotEmpty;
  }

  /// Só as fazendas do cliente escolhido (defesa extra contra lista de outro
  /// cliente; fazendas sem clientId, recém-criadas, são mantidas).
  List<Farm> _farmsOfSelectedClient(DrawingClientState state) {
    final id = _effectiveReviewClientId(state);
    if (id == null) return const [];
    return state.farms
        .where((f) => f.clientId.isEmpty || f.clientId == id)
        .toList();
  }

  /// Troca de cliente: limpa fazenda/busca e recarrega só as do novo cliente.
  void _onClientChosen(Client client) {
    SoloforteKeyboardDismiss.dismiss();
    _rebuild(() {
      _selectedClient = client;
      _selectedFarm = null;
      _farmQuery = '';
      _clientQuery = '';
    });
    _clientSearchController.clear();
    _farmSearchController.clear();
    ref.read(drawingClientProvider.notifier).loadFarms(client.id);
  }

  void _clearClientSelection() {
    _rebuild(() {
      _selectedClient = null;
      _selectedFarm = null;
      _farmQuery = '';
      _clientQuery = '';
    });
    _clientSearchController.clear();
    _farmSearchController.clear();
    ref.read(drawingClientProvider.notifier).clearFarms();
  }

  /// Destrava cliente/fazenda vindos do fluxo Map-First para o consultor trocar.
  void _unlockPreSelection() {
    ref.read(drawingClientProvider.notifier).clearPreSelection();
    _clearClientSelection();
    if (_isConsultant) {
      ref.read(drawingClientProvider.notifier).loadClients();
    }
  }

  // Antigo helper de limpar form
  void _resetReviewForm() {
    _nomeController.text = _defaultNomeForSketch(widget.controller);
    // _descricaoController.clear(); // Removed as per instruction
    final clientState = ref.read(drawingClientProvider);
    final preserveContextClient = clientState.preSelectedClientId != null;
    final preserveContextFarm = clientState.preSelectedFarmId != null;
    _rebuild(() {
      if (!preserveContextClient) _selectedClient = null;
      if (!preserveContextFarm) _selectedFarm = null;
      _clientQuery = '';
      _farmQuery = '';
    });
    _clientSearchController.clear();
    _farmSearchController.clear();
  }

  InputDecoration _sheetFieldDecoration({Widget? suffixIcon}) {
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    final fillColor = v.cardBackground;
    final focusBorder = v.accent;
    return InputDecoration(
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: isIos ? BorderSide(color: v.cardBorder) : BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: isIos ? BorderSide(color: v.cardBorder) : BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: focusBorder),
      ),
    );
  }

  Future<void> _exportSelected(
    BuildContext context,
    DrawingFeature feature,
  ) async {
    final format = await _selectExportFormat(context);
    if (format == null || !context.mounted) return;
    final shareOrigin = resolveSharePositionOrigin(context);
    await ref
        .read(drawingExportProvider.notifier)
        .exportFeature(
          feature,
          format: format,
          sharePositionOrigin: shareOrigin,
        );
  }

  Future<void> _exportAll(BuildContext context) async {
    final format = await _selectExportFormat(context);
    if (format == null || !context.mounted) return;
    final shareOrigin = resolveSharePositionOrigin(context);
    await ref
        .read(drawingExportProvider.notifier)
        .exportAll(
          widget.controller.features,
          format: format,
          sharePositionOrigin: shareOrigin,
        );
  }

  Future<DrawingExportFormat?> _selectExportFormat(BuildContext context) async {
    final v = SoloForteSheetVisuals.of(context);
    // Sem backgroundColor hardcoded — chrome iOS Azul via showSoloForteSheet.
    return showSoloForteSheet<DrawingExportFormat>(
      context: context,
      builder: (ctx) {
        final isIos = soloForteSheetIsIos(ctx);
        final titleColor = v.isIos ? v.titleColor : null;
        final subtitleColor = isIos ? v.subtitleColor : null;
        final iconColor = v.accent;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  'Formato de exportação',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
              ),
              ..._ExportOption.values.map(
                (opt) => ListTile(
                  leading: Icon(opt.icon, color: iconColor),
                  title: Text(opt.label, style: TextStyle(color: titleColor)),
                  subtitle: Text(
                    opt.subtitle,
                    style: TextStyle(color: subtitleColor),
                  ),
                  onTap: () => _popLocalDialog(ctx, opt.format),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<(double, double)?> _askMoveDelta(BuildContext context) async {
    final latController = TextEditingController(text: '0.0000');
    final lngController = TextEditingController(text: '0.0000');
    return showDialog<(double, double)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mover polígonos'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: latController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Delta latitude'),
            ),
            TextField(
              controller: lngController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(labelText: 'Delta longitude'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _popLocalDialog(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final dLat = double.tryParse(latController.text);
              final dLng = double.tryParse(lngController.text);
              if (dLat == null || dLng == null) return;
              _popLocalDialog(ctx, (dLat, dLng));
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
  }

  Future<String?> _askGroupName(
    BuildContext context,
    String? initialValue,
  ) async {
    final controller = TextEditingController(text: initialValue ?? '');
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Selecionar por grupo'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Nome do grupo'),
        ),
        actions: [
          TextButton(
            onPressed: () => _popLocalDialog(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => _popLocalDialog(ctx, controller.text.trim()),
            child: const Text('Selecionar'),
          ),
        ],
      ),
    );
  }
}
