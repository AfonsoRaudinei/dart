part of 'occurrence_creation_sheet.dart';

/// Valores de plantio que vão para a ocorrência ao salvar.
typedef _PlantioSubmitValues = ({
  String? cultivar,
  String? cultura,
  String? safra,
  String? dataPlantio,
  String? dataFimPlantio,
  String? dataEmergencia,
  int? cicloDias,
});

String? _trimmedOrNull(String value) {
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

extension _OccurrenceCreationSheetPlantioContext
    on _OccurrenceCreationSheetState {
  /// Data da ocorrência em edição; null (agora) na criação.
  DateTime? get _plantioReferenceDate => widget.initialOccurrence?.createdAt;

  /// Criação: talhão do prefill. Edição: talhão salvo ou o do pin.
  /// Build observa ([watch]); o submit lê o mesmo talhão sem observar.
  String? _plantioFieldId({required bool watch}) {
    final occurrence = widget.initialOccurrence;
    final own = occurrence == null
        ? _usableTalhaoPrefill?.fieldId
        : occurrence.fieldId;
    if (own != null && own.trim().isNotEmpty) return own.trim();
    final location = occurrenceLocationProvider(_locationQuery);
    return (watch ? ref.watch(location) : ref.read(location))
        .valueOrNull
        ?.fieldId;
  }

  /// Pino no talhão: o cliente do desenho ou da fazenda entra sozinho.
  void _watchTalhaoClient() {
    if (widget.initialOccurrence != null ||
        widget.continuationOccurrenceId != null ||
        _isAreaVisitada ||
        _clientTouched ||
        _selectedClient != null ||
        (_draftClientId?.trim().isNotEmpty ?? false)) {
      return;
    }
    final clientId =
        ref
            .watch(occurrenceLocationProvider(_locationQuery))
            .valueOrNull
            ?.clientId
            ?.trim() ??
        '';
    if (clientId.isEmpty || _talhaoClientId == clientId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          _clientTouched ||
          _selectedClient != null ||
          (_draftClientId?.trim().isNotEmpty ?? false)) {
        return;
      }
      final clients = await _clientsFuture;
      if (!mounted ||
          _clientTouched ||
          _selectedClient != null ||
          (_draftClientId?.trim().isNotEmpty ?? false)) {
        return;
      }
      final selected = await _clientSummaryFor(clients, clientId);
      if (!mounted ||
          _clientTouched ||
          _selectedClient != null ||
          (_draftClientId?.trim().isNotEmpty ?? false)) {
        return;
      }
      _notifyStateChanged(() {
        _talhaoClientId = clientId;
        if (selected != null) _selectedClient = selected;
      });
      _persistDraft();
    });
  }

  /// Chamado no build: resolve o contexto e guarda o card somente leitura.
  void _watchPlantioContext() {
    final fieldId = _plantioFieldId(watch: true);
    _discardAutofillFromOtherField(fieldId);
    final context = fieldId == null
        ? null
        : ref
              .watch(
                occurrencePlantioContextProvider((
                  fieldId: fieldId,
                  referenceDate: _plantioReferenceDate,
                )),
              )
              .valueOrNull;
    final effective = _effectivePlantioContext(context);
    _plantioSummary = _isAreaVisitada || _isPlantio ? null : effective;
    _schedulePlantioContextEffects(fieldId, context, effective);
  }

  /// Na criação o talhão muda com o cliente: o que veio do anterior sai.
  void _discardAutofillFromOtherField(String? fieldId) {
    final source = _plantioAutofill['fieldId'];
    if (widget.initialOccurrence != null || source == null) return;
    if (source == fieldId) return;
    // Ainda resolvendo o talhão: não é uma troca.
    if (fieldId == null &&
        ref.read(occurrenceLocationProvider(_locationQuery)).isLoading) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _patchForm(_clearPlantioAutofill);
    });
  }

  /// Apaga só o que continua igual ao preenchido: o digitado fica.
  void _clearPlantioAutofill() {
    void clear(TextEditingController controller, String key) {
      if (controller.text == _plantioAutofill[key]) controller.clear();
    }

    DateTime? keep(DateTime? date, String key) =>
        _isoDate(date) == _plantioAutofill[key] ? null : date;

    clear(_culturaCtrl, 'cultura');
    clear(_cultivarCtrl, 'cultivar');
    clear(_safraCtrl, 'safra');
    clear(_cicloDiasCtrl, 'ciclo');
    _dataPlantio = keep(_dataPlantio, 'inicio');
    _dataFimPlantio = keep(_dataFimPlantio, 'fim');
    _dataEmergencia = keep(_dataEmergencia, 'emergencia');
    if (_estadioSugerido) {
      _estadio = null;
      _estadioSugerido = false;
    }
    _plantioAutofill = const {};
    _plantioContextApplied = false;
    _estadioSuggestionDone = false;
  }

  /// Edição mescla: valores da ocorrência primeiro, vazios do contexto.
  OccurrencePlantioContext? _effectivePlantioContext(
    OccurrencePlantioContext? context,
  ) {
    if (context == null) return null;
    final occurrence = widget.initialOccurrence;
    final effective = occurrence == null
        ? context
        : mergeOccurrencePlantioContext(occurrence, context);
    return effective.isEmpty ? null : effective;
  }

  void _schedulePlantioContextEffects(
    String? fieldId,
    OccurrencePlantioContext? context,
    OccurrencePlantioContext? effective,
  ) {
    if (context == null || effective == null) return;
    final fillPlantio =
        widget.initialOccurrence == null &&
        _isPlantio &&
        !_plantioContextApplied;
    final suggest = !_estadioSuggestionDone && !_isAreaVisitada && !_isPlantio;
    if (!fillPlantio && !suggest) return;
    if (fillPlantio) _plantioContextApplied = true;
    if (suggest) _estadioSuggestionDone = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (fillPlantio) _fillPlantioFromContext(fieldId!, context);
      final estadio = suggest && _estadio == null
          ? suggestedEstadioForDae(
              dae: occurrenceCalendarAgeDays(
                parseOccurrenceIsoDate(effective.dataEmergencia),
                _plantioReferenceDate ?? DateTime.now(),
              ),
              cultura: effective.cultura,
            )
          : null;
      _notifyStateChanged(() {
        if (estadio != null) {
          _estadio = estadio;
          _estadioSugerido = true;
          _plantioAutofill = {..._plantioAutofill, 'fieldId': fieldId!};
        }
      });
      // O rascunho precisa lembrar o que foi preenchido sozinho.
      _persistDraft();
    });
  }

  /// Plantio novo no talhão: campos vazios recebem o plantio vigente.
  void _fillPlantioFromContext(
    String fieldId,
    OccurrencePlantioContext context,
  ) {
    final filled = <String, String>{'fieldId': fieldId};
    void fill(TextEditingController controller, String key, String? value) {
      if (controller.text.trim().isEmpty && value != null) {
        filled[key] = value;
        controller.text = value;
      }
    }

    DateTime? fillDate(DateTime? current, String key, String? iso) {
      if (current != null) return current;
      final date = parseOccurrenceIsoDate(iso);
      if (date != null) filled[key] = _isoDate(date)!;
      return date;
    }

    fill(_culturaCtrl, 'cultura', context.cultura);
    fill(_cultivarCtrl, 'cultivar', context.cultivar);
    fill(_safraCtrl, 'safra', context.safra);
    fill(_cicloDiasCtrl, 'ciclo', context.cicloDias?.toString());
    _dataPlantio = fillDate(_dataPlantio, 'inicio', context.dataPlantio);
    _dataFimPlantio = fillDate(_dataFimPlantio, 'fim', context.dataFimPlantio);
    _dataEmergencia = fillDate(
      _dataEmergencia,
      'emergencia',
      context.dataEmergencia,
    );
    _plantioAutofill = {..._plantioAutofill, ...filled};
  }

  void _selectEstadio(EstadioData? estadio) => _patchForm(() {
    _estadio = estadio;
    _estadioSugerido = false;
  });

  Widget? _buildEstadioSugeridoHint(Color muted) {
    if (!_estadioSugerido || _estadio == null) return null;
    return Padding(
      key: const Key('occurrence_estadio_sugerido_hint'),
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Text(
        'Sugerido pelos dias de lavoura',
        style: TextStyle(color: muted, fontSize: 12),
      ),
    );
  }

  /// Com contexto: card somente leitura. Sem: bloco editável de antes.
  Widget _buildPlantioDataBlock() {
    final summary = _plantioSummary;
    if (summary == null) return _buildCultivarPlantioBlock();
    return OccurrencePlantioSummaryCard(
      plantio: summary,
      referenceDate: _plantioReferenceDate,
    );
  }

  List<Widget> _buildCulturaSafraFields() => [
    const SizedBox(height: 10),
    OccurrenceDarkField(
      controller: _culturaCtrl,
      label: 'Cultura',
      hint: 'ex.: Soja',
    ),
    const SizedBox(height: 10),
    OccurrenceDarkField(
      controller: _safraCtrl,
      label: 'Safra',
      hint: 'ex.: 2026/2027',
    ),
  ];

  /// Card somente leitura ativo: valores do contexto (na edição já mesclados
  /// com os da ocorrência). Senão, os campos do formulário.
  _PlantioSubmitValues _plantioValuesForSubmit() {
    final summary = _plantioSummary;
    if (summary != null) {
      return (
        cultivar: summary.cultivar,
        cultura: summary.cultura,
        safra: summary.safra,
        dataPlantio: summary.dataPlantio,
        dataFimPlantio: summary.dataFimPlantio,
        dataEmergencia: summary.dataEmergencia,
        cicloDias: summary.cicloDias,
      );
    }
    final inicio = _dataPlantio;
    final safra =
        _trimmedOrNull(_safraCtrl.text) ??
        (_isPlantio && inicio != null ? safraFromPlantio(inicio) : null);
    return (
      cultivar: _trimmedOrNull(_cultivarCtrl.text),
      cultura: _trimmedOrNull(_culturaCtrl.text),
      safra: safra,
      dataPlantio: _isoDate(inicio),
      dataFimPlantio: _isoDate(_dataFimPlantio),
      dataEmergencia: _isoDate(_dataEmergencia),
      cicloDias: parseOccurrenceCicloDias(_cicloDiasCtrl.text),
    );
  }

  /// Plantios do talhão já carregados pelo contexto observado no build.
  /// Lido antes do confirm (o host fecha o sheet ao salvar). Ainda sem
  /// valor → null, e a edição não grava no talhão.
  List<Occurrence>? _loadedPlantiosForWriteBack(String? fieldId) {
    if (widget.initialOccurrence == null || !_isPlantio) return null;
    if (fieldId == null || fieldId.trim().isEmpty) return null;
    return ref
        .read(occurrencePlantioOccurrencesProvider(fieldId.trim()))
        .valueOrNull;
  }

  /// Criação de Plantio sempre grava; edição só se for o mais recente da safra.
  bool _shouldWriteBackPlantio({
    required String fieldId,
    required _PlantioSubmitValues values,
    required List<Occurrence>? plantios,
  }) {
    if (!_isPlantio) return false;
    final occurrence = widget.initialOccurrence;
    if (occurrence == null) return true;
    if (plantios == null) return false;
    final edited = occurrence.copyWith(
      category: 'plantio',
      fieldId: fieldId,
      safra: values.safra,
      clearSafra: values.safra == null,
      dataPlantio: values.dataPlantio,
      clearDataPlantio: values.dataPlantio == null,
    );
    return isLatestPlantioInSafra(
      fieldId: fieldId,
      plantio: edited,
      plantioOccurrences: plantios,
    );
  }
}
