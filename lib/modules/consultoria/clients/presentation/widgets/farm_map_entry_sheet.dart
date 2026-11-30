import 'package:soloforte_app/core/utils/area_display_format.dart';
import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/core/ui/sheets/soloforte_sheet.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/agronomic_models.dart';
import 'package:soloforte_app/modules/consultoria/clients/domain/client.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/widgets/brazilian_state_dropdown.dart';
import 'package:soloforte_app/modules/consultoria/farms/data/repositories/farm_repository.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';
import 'package:uuid/uuid.dart';
import 'client_sheet_form_padding.dart';

enum FarmMapEntryMode {
  draw('desenho'),
  import('importar');

  const FarmMapEntryMode(this.queryValue);

  final String queryValue;

  String get title => switch (this) {
    FarmMapEntryMode.draw => 'Preparar desenho',
    FarmMapEntryMode.import => 'Preparar importação',
  };

  String get continueLabel => switch (this) {
    FarmMapEntryMode.draw => 'Continuar para desenhar',
    FarmMapEntryMode.import => 'Continuar para importar',
  };
}

Uri buildFarmMapUri({
  required Client client,
  required Farm farm,
  required FarmMapEntryMode mode,
}) {
  return Uri(
    path: AppRoutes.map,
    queryParameters: {
      'modo': mode.queryValue,
      'clienteId': client.id,
      'clienteNome': client.name,
      'fazendaId': farm.id,
      'fazendaNome': farm.name,
    },
  );
}

class FarmDraftData {
  final String name;
  final String city;
  final String state;
  final double areaHa;

  const FarmDraftData({
    required this.name,
    required this.city,
    required this.state,
    required this.areaHa,
  });
}

class FarmMapEntrySheet extends StatefulWidget {
  final Client client;
  final FarmMapEntryMode mode;
  final Future<List<Farm>> Function(String clientId) loadFarms;
  final Future<Farm> Function(String clientId, FarmDraftData draft) createFarm;
  final ValueChanged<Farm> onConfirmed;

  const FarmMapEntrySheet({
    super.key,
    required this.client,
    required this.mode,
    required this.loadFarms,
    required this.createFarm,
    required this.onConfirmed,
  });

  @override
  State<FarmMapEntrySheet> createState() => _FarmMapEntrySheetState();
}

class _FarmMapEntrySheetState extends State<FarmMapEntrySheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _areaController = TextEditingController();
  String? _selectedUf;

  List<Farm> _farms = const [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _showCreateForm = false;
  String? _selectedFarmId;

  @override
  void initState() {
    super.initState();
    _cityController.text = widget.client.city;
    _selectedUf = BrazilianStateDropdown.resolveInitialUf(widget.client.state);
    _loadFarms();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    super.dispose();
  }

  Future<void> _loadFarms() async {
    setState(() => _isLoading = true);
    try {
      final farms = await widget.loadFarms(widget.client.id);
      if (!mounted) return;
      setState(() {
        _farms = farms;
        _isLoading = false;
        _showCreateForm = farms.isEmpty;
        if (farms.length == 1) {
          _selectedFarmId = farms.first.id;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _farms = const [];
        _isLoading = false;
        _showCreateForm = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível carregar as fazendas do cliente.'),
        ),
      );
    }
  }

  double _parseArea(String value) {
    return double.tryParse(value.replaceAll(',', '.').trim()) ?? 0;
  }

  Farm? get _selectedFarm {
    for (final farm in _farms) {
      if (farm.id == _selectedFarmId) return farm;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSaving) return;

    if (_showCreateForm) {
      if (_formKey.currentState?.validate() != true) return;
      setState(() => _isSaving = true);
      try {
        final createdFarm = await widget.createFarm(
          widget.client.id,
          FarmDraftData(
            name: _nameController.text.trim(),
            city: _cityController.text.trim(),
            state: _selectedUf!.toUpperCase(),
            areaHa: _parseArea(_areaController.text),
          ),
        );
        if (!mounted) return;
        widget.onConfirmed(createdFarm);
      } finally {
        if (mounted) {
          setState(() => _isSaving = false);
        }
      }
      return;
    }

    final selectedFarm = _selectedFarm;
    if (selectedFarm == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione uma fazenda para continuar.')),
      );
      return;
    }
    widget.onConfirmed(selectedFarm);
  }

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    final titleColor =
        v.isIos ? v.titleColor : null;
    final subtitleColor =
        v.isIos ? v.subtitleColor : v.inputHint;
    final ctaBg = isIos
        ? v.ctaBackground
        : context.themeAccent;
    final ctaFg =
        v.ctaText;
    final ctaRadius =
        v.ctaRadius;
    // Modal já pinta prata iOS — evitar segundo painel opaco (“dois sheets”).
    final sheetBg =
        v.isIos ? Colors.transparent : v.sheetBackground;
    final sheetRadius =
        v.sheetRadius;
    final handleColor = isIos
        ? v.handleColor
        : const Color(0xFFC5C5C7);

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(sheetRadius)),
      ),
      padding: clientSheetFormPadding(context),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Theme(
            data: ThemeData.light().copyWith(
              colorScheme: ColorScheme.light(primary: ctaBg),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: v.handleSize.width,
                    height: v.handleSize.height,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: handleColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Text(
                  widget.mode.title,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Escolha uma fazenda existente ou cadastre uma nova antes de abrir o mapa para ${widget.mode == FarmMapEntryMode.draw ? 'desenhar' : 'importar o arquivo'}.',
                  style: TextStyle(fontSize: 14, color: subtitleColor),
                ),
                const SizedBox(height: 20),
                _buildClientSummary(isIos),
                const SizedBox(height: 20),
                if (_isLoading)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (_farms.isNotEmpty) _buildFarmList(isIos),
                  const SizedBox(height: 12),
                  _buildToggleAction(isIos),
                  if (_showCreateForm) ...[
                    const SizedBox(height: 16),
                    _buildCreateForm(isIos),
                  ],
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ctaBg,
                      foregroundColor: ctaFg,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(ctaRadius),
                      ),
                    ),
                    onPressed: (_isLoading || _isSaving) ? null : _submit,
                    child: Text(
                      _isSaving ? 'Salvando...' : widget.mode.continueLabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildClientSummary(bool isIos) {
    final v = SoloForteSheetVisuals.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isIos
            ? v.cardBackground
            : const Color(0xFFF7F7FA),
        borderRadius: BorderRadius.circular(
          v.cardRadius,
        ),
        border: isIos
            ? Border.all(color: v.cardBorder)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cliente',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isIos
                  ? v.subtitleColor
                  : v.inputHint,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.client.name,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: v.isIos ? v.titleColor : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFarmList(bool isIos) {
    final v = SoloForteSheetVisuals.of(context);
    final accent =
        isIos ? v.iconStroke : context.themeAccent;
    final selectedBg = isIos
        ? v.cardBackground
        : const Color(0xFFEFFAF2);
    final unselectedBg =
        isIos ? v.sheetBackground : v.cardBackground;
    final unselectedBorder = isIos
        ? v.cardBorder
        : const Color(0xFFE2E2E8);
    final titleColor =
        v.isIos ? v.titleColor : null;
    final mutedColor =
        v.isIos ? v.subtitleColor : v.inputHint;
    final unchecked =
        v.isIos ? v.subtitleColor : v.inputHint;
    final radius = v.cardRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fazendas cadastradas',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: titleColor,
          ),
        ),
        const SizedBox(height: 12),
        ..._farms.map((farm) {
          final selected = farm.id == _selectedFarmId;
          final location = [
            if (farm.city.trim().isNotEmpty) farm.city.trim(),
            if (farm.state.trim().isNotEmpty) farm.state.trim().toUpperCase(),
          ].join(' - ');
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedFarmId = farm.id;
                _showCreateForm = false;
              });
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: selected ? selectedBg : unselectedBg,
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(
                  color: selected ? accent : unselectedBorder,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          farm.name,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: titleColor,
                          ),
                        ),
                        if (location.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            location,
                            style: TextStyle(
                              fontSize: 13,
                              color: mutedColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatHectares(farm.totalAreaHa),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 20,
                        color: selected ? accent : unchecked,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildToggleAction(bool isIos) {
    final v = SoloForteSheetVisuals.of(context);
    final hasFarms = _farms.isNotEmpty;
    final accent =
        isIos ? v.iconStroke : context.themeAccent;
    return TextButton.icon(
      onPressed: () {
        setState(() {
          _showCreateForm = !_showCreateForm;
          if (_showCreateForm) {
            _selectedFarmId = null;
          }
        });
      },
      icon: Icon(
        _showCreateForm && hasFarms ? Icons.list_alt : Icons.add,
        color: accent,
      ),
      label: Text(
        _showCreateForm && hasFarms
            ? 'Usar fazenda existente'
            : 'Cadastrar nova fazenda',
        style: TextStyle(color: accent),
      ),
    );
  }

  Widget _buildCreateForm(bool isIos) {
    final v = SoloForteSheetVisuals.of(context);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nova fazenda',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: v.isIos ? v.titleColor : null,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nome da fazenda'),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe o nome da fazenda';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _cityController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Município'),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Informe o município';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          BrazilianStateDropdown(
            value: _selectedUf,
            onChanged: (value) => setState(() => _selectedUf = value),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Selecione a UF';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _areaController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Área total (ha)'),
            validator: (value) {
              final area = _parseArea(value ?? '');
              if (area <= 0) {
                return 'Informe uma área maior que zero';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }
}

Future<void> showFarmMapEntrySheet(
  BuildContext context, {
  required Client client,
  required FarmMapEntryMode mode,
}) {
  final repository = FarmRepository();

  return showSoloForteSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    showDragHandle: false,
    useSafeArea: false,
    shape: const RoundedRectangleBorder(),
    clipBehavior: Clip.none,
    builder: (_) => FarmMapEntrySheet(
      client: client,
      mode: mode,
      loadFarms: repository.getFarmsByClientId,
      createFarm: (clientId, draft) async {
        final farm = Farm(
          id: const Uuid().v4(),
          name: draft.name,
          city: draft.city,
          state: draft.state,
          totalAreaHa: draft.areaHa,
          fields: const [],
        );
        await repository.saveFarm(farm, clientId);
        return farm;
      },
      onConfirmed: (farm) {
        final target = buildFarmMapUri(
          client: client,
          farm: farm,
          mode: mode,
        ).toString();
        // Pós-frame: evita race pop(sheet) + context.go — em frames
        // onde o Navigator ainda está locked, o Map-First (`modo=desenho`)
        // às vezes não abre o DrawingSheet (bug intermitente).
        Navigator.of(context, rootNavigator: false).pop();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          context.go(target);
        });
      },
    ),
  );
}
