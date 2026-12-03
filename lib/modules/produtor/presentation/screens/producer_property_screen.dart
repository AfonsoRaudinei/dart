import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/layout_constants.dart';
import '../../../../core/geo/geo_json_polygon_geometry.dart';
import '../../../../core/html_templates/html_report_viewer.dart';
import '../../../../core/html_templates/ocorrencia_html_renderer.dart';
import '../../../../core/services/sync_orchestrator.dart';
import '../../../../core/state/map_state.dart';
import '../../../../core/ui/field_geometry_export.dart';
import '../../../../core/ui/talhao_map_preview.dart';
import '../../../../core/utils/area_display_format.dart';
import 'package:soloforte_app/core/ui/keyboard_dismiss.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/utils/user_facing_error.dart';
import '../../../../ui/theme/premium/design_tokens.dart';
import '../../data/producer_link_models.dart';
import '../../data/producer_link_repository.dart';
import '../../data/producer_linked_report.dart';
import '../../data/producer_property_repository.dart';
import '../../../../ui/components/premium/premium_card.dart';
import '../../../../ui/components/shared_clients/leave_shared_client.dart';
import '../widgets/producer_page_title.dart';

part 'producer_property_consultant.dart';
part 'producer_property_forms.dart';
part 'producer_property_linked_farm.dart';
part 'producer_property_reports.dart';

String _tokenAcceptErrorMessage(Object error) {
  if (error is FormatException) {
    return error.message;
  }
  return userFacingError(error, action: 'Não foi possível vincular');
}

class ProducerPropertyScreen extends ConsumerStatefulWidget {
  const ProducerPropertyScreen({super.key});

  @override
  ConsumerState<ProducerPropertyScreen> createState() =>
      _ProducerPropertyScreenState();
}

class _ProducerPropertyScreenState
    extends ConsumerState<ProducerPropertyScreen> {
  final _tokenController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    SoloforteKeyboardDismiss.dismiss();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _acceptToken() async {
    SoloforteKeyboardDismiss.dismiss();
    final token = _tokenController.text.trim();
    if (token.isEmpty || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await ref.read(producerLinkRepositoryProvider).acceptToken(token);
      ref.invalidate(producerPropertyDashboardProvider);
      _tokenController.clear();
      final orchestrator = ref.read(syncOrchestratorProvider);
      unawaited(() async {
        try {
          await orchestrator.triggerSync(SyncPriority.immediate);
        } catch (_) {}
      }());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Propriedade vinculada com sucesso.')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = _tokenAcceptErrorMessage(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFFFF3B30),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _saveFarm({ProducerOwnFarm? farm}) async {
    final result = await _showFarmFormDialog(context, farm: farm);
    if (result == null) return;

    await ref
        .read(producerPropertyRepositoryProvider)
        .saveOwnFarm(
          farmId: farm?.id,
          name: result.name,
          city: result.city,
          state: result.state,
          areaHa: result.areaHa,
        );
    // Adia o invalidate para depois do frame atual: chamá-lo em seguida ao
    // Navigator.pop() do diálogo faz o rebuild colidir com a animação de
    // transição da rota (Listenable.merge do framework tenta usar um
    // AnimationController já disposed) e derruba o app com
    // "_dependents.isEmpty: is not true".
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(producerPropertyDashboardProvider);
    });
  }

  Future<void> _saveField(
    ProducerOwnFarm farm, {
    ProducerOwnField? field,
  }) async {
    final result = await _showFieldFormDialog(context, field: field);
    if (result == null) return;

    await ref
        .read(producerPropertyRepositoryProvider)
        .saveOwnField(
          fieldId: field?.id,
          farmId: farm.id,
          name: result.name,
          areaHa: result.areaHa,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(producerPropertyDashboardProvider);
    });
  }

  Future<void> _deleteFarm(ProducerOwnFarm farm) async {
    final confirmed = await _confirmDelete(
      context,
      title: 'Excluir fazenda?',
      message: 'A fazenda "${farm.name}" será removida da sua propriedade.',
    );
    if (confirmed != true) return;

    try {
      await ref.read(producerPropertyRepositoryProvider).deleteOwnFarm(farm.id);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(producerPropertyDashboardProvider);
      });
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Fazenda excluída.')));
    } on StateError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _deleteField(ProducerOwnField field) async {
    final confirmed = await _confirmDelete(
      context,
      title: 'Excluir talhão?',
      message: 'O talhão "${field.name}" será removido da sua propriedade.',
    );
    if (confirmed != true) return;

    await ref.read(producerPropertyRepositoryProvider).deleteOwnField(field.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(producerPropertyDashboardProvider);
    });
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Talhão excluído.')));
  }

  void _openDrawing(ProducerOwnProperty property, ProducerOwnFarm farm) {
    SoloforteKeyboardDismiss.dismiss();
    context.go(
      Uri(
        path: AppRoutes.map,
        queryParameters: {
          'modo': 'desenho',
          'clienteId': property.clientId,
          'fazendaId': farm.id,
        },
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(producerPropertyDashboardProvider);

    return SoloforteKeyboardDismiss(
      child: Scaffold(
        backgroundColor: context.premiumBackground,
        body: SafeArea(
          child: Column(
            children: [
              const ProducerPageTitle('Minha propriedade'),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(producerPropertyDashboardProvider);
                    await ref.read(producerPropertyDashboardProvider.future);
                  },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, kFabSafeArea),
                    children: [
                      dashboardAsync.when(
                        data: (dashboard) => _DashboardContent(
                          dashboard: dashboard,
                          tokenController: _tokenController,
                          isSubmittingToken: _isSubmitting,
                          onSubmitToken: _acceptToken,
                          onAddFarm: () => _saveFarm(),
                          onEditFarm: (farm) => _saveFarm(farm: farm),
                          onDeleteFarm: _deleteFarm,
                          onAddField: (farm) => _saveField(farm),
                          onEditField: (farm, field) =>
                              _saveField(farm, field: field),
                          onDeleteField: (_, field) => _deleteField(field),
                          onOpenDrawing: _openDrawing,
                        ),
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (_, __) => _RetryState(
                          onRetry: () =>
                              ref.invalidate(producerPropertyDashboardProvider),
                        ),
                      ),
                    ],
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

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.dashboard,
    required this.tokenController,
    required this.isSubmittingToken,
    required this.onSubmitToken,
    required this.onAddFarm,
    required this.onEditFarm,
    required this.onDeleteFarm,
    required this.onAddField,
    required this.onEditField,
    required this.onDeleteField,
    required this.onOpenDrawing,
  });

  final ProducerPropertyDashboard dashboard;
  final TextEditingController tokenController;
  final bool isSubmittingToken;
  final VoidCallback onSubmitToken;
  final VoidCallback onAddFarm;
  final ValueChanged<ProducerOwnFarm> onEditFarm;
  final ValueChanged<ProducerOwnFarm> onDeleteFarm;
  final ValueChanged<ProducerOwnFarm> onAddField;
  final void Function(ProducerOwnFarm farm, ProducerOwnField field) onEditField;
  final void Function(ProducerOwnFarm farm, ProducerOwnField field)
  onDeleteField;
  final void Function(ProducerOwnProperty property, ProducerOwnFarm farm)
  onOpenDrawing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OwnPropertySection(
          property: dashboard.ownProperty,
          linkedFarms: producerFarmsForProducer(
            own: dashboard.ownProperty,
            linkedClients: dashboard.linkedClients,
          ).where((farm) => farm.sharedByConsultant).toList(growable: false),
          onAddFarm: onAddFarm,
          onEditFarm: onEditFarm,
          onDeleteFarm: onDeleteFarm,
          onAddField: onAddField,
          onEditField: onEditField,
          onDeleteField: onDeleteField,
          onOpenDrawing: onOpenDrawing,
        ),
        const SizedBox(height: 20),
        _ConsultantDataSection(
          linkedClients: dashboard.linkedClients,
          tokenController: tokenController,
          isSubmittingToken: isSubmittingToken,
          onSubmitToken: onSubmitToken,
        ),
      ],
    );
  }
}

class _OwnPropertySection extends StatelessWidget {
  const _OwnPropertySection({
    required this.property,
    required this.linkedFarms,
    required this.onAddFarm,
    required this.onEditFarm,
    required this.onDeleteFarm,
    required this.onAddField,
    required this.onEditField,
    required this.onDeleteField,
    required this.onOpenDrawing,
  });

  final ProducerOwnProperty property;
  final List<ProducerOwnFarm> linkedFarms;
  final VoidCallback onAddFarm;
  final ValueChanged<ProducerOwnFarm> onEditFarm;
  final ValueChanged<ProducerOwnFarm> onDeleteFarm;
  final ValueChanged<ProducerOwnFarm> onAddField;
  final void Function(ProducerOwnFarm farm, ProducerOwnField field) onEditField;
  final void Function(ProducerOwnFarm farm, ProducerOwnField field)
  onDeleteField;
  final void Function(ProducerOwnProperty property, ProducerOwnFarm farm)
  onOpenDrawing;

  @override
  Widget build(BuildContext context) {
    final expandFarms = property.farms.length + linkedFarms.length <= 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _IdentityCard(name: property.name, email: property.email),
        const SizedBox(height: 12),
        if (!property.hasFarms && linkedFarms.isEmpty)
          const PremiumEmptyCard(
            icon: Icons.agriculture_outlined,
            message: 'Nenhuma fazenda cadastrada ainda.',
          )
        else ...[
          ...property.farms.map(
            (farm) => _OwnFarmTile(
              key: ValueKey(farm.id),
              farm: farm,
              initiallyExpanded: expandFarms,
              onEditFarm: () => onEditFarm(farm),
              onDeleteFarm: () => onDeleteFarm(farm),
              onAddField: () => onAddField(farm),
              onOpenDrawing: () => onOpenDrawing(property, farm),
              onEditField: (field) => onEditField(farm, field),
              onDeleteField: (field) => onDeleteField(farm, field),
            ),
          ),
          ...linkedFarms.map(
            (farm) => _LinkedFarmTile(
              key: ValueKey(farm.id),
              farm: farm,
              initiallyExpanded: expandFarms,
            ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onAddFarm,
          icon: const Icon(Icons.add),
          label: const Text('Cadastrar fazenda'),
        ),
      ],
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.name, required this.email});

  final String name;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    return PremiumCard(
      child: Row(
        children: [
          PremiumIconSquare(
            text: trimmed.isEmpty
                ? '?'
                : trimmed.characters.first.toUpperCase(),
            size: 48,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Caption('Minha área'),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: context.premiumTextPrimary,
                  ),
                ),
                if ((email ?? '').isNotEmpty) _Caption(email!),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OwnFarmTile extends StatelessWidget {
  const _OwnFarmTile({
    super.key,
    required this.farm,
    required this.initiallyExpanded,
    required this.onEditFarm,
    required this.onDeleteFarm,
    required this.onAddField,
    required this.onOpenDrawing,
    required this.onEditField,
    required this.onDeleteField,
  });

  final ProducerOwnFarm farm;
  final bool initiallyExpanded;
  final VoidCallback onEditFarm;
  final VoidCallback onDeleteFarm;
  final VoidCallback onAddField;
  final VoidCallback onOpenDrawing;
  final ValueChanged<ProducerOwnField> onEditField;
  final ValueChanged<ProducerOwnField> onDeleteField;

  @override
  Widget build(BuildContext context) {
    return _FarmCard(
      farm: farm,
      areaHa: farm.areaHa,
      initiallyExpanded: initiallyExpanded,
      actions: [
        IconButton(
          tooltip: 'Editar fazenda',
          icon: const Icon(Icons.edit_outlined, size: 19),
          onPressed: onEditFarm,
        ),
        IconButton(
          tooltip: 'Excluir fazenda',
          icon: const Icon(Icons.delete_outline, size: 19, color: Colors.red),
          onPressed: onDeleteFarm,
        ),
      ],
      children: [
        Row(
          children: [
            const Expanded(child: _SectionTitle('Talhões')),
            TextButton.icon(
              onPressed: onAddField,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Talhão'),
            ),
          ],
        ),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: onOpenDrawing,
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('Desenhar ou importar KML/KMZ'),
          ),
        ),
        if (farm.fields.isEmpty)
          const _MutedText('Nenhum talhão cadastrado.')
        else
          ...farm.fields.map(
            (field) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                field.hasGeometry
                    ? Icons.polyline_outlined
                    : Icons.grid_view_outlined,
              ),
              title: Text(field.name),
              subtitle: Text(
                [
                  formatHectares(field.areaHa),
                  if (field.hasGeometry) 'com mapa',
                ].join(' • '),
              ),
              trailing: Wrap(
                spacing: 2,
                children: [
                  IconButton(
                    tooltip: 'Editar talhão',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => onEditField(field),
                  ),
                  IconButton(
                    tooltip: 'Excluir talhão',
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => onDeleteField(field),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );
  }
}

class _MutedText extends StatelessWidget {
  const _MutedText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(text, style: TextStyle(color: context.premiumTextSecondary)),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        height: 1.35,
        color: context.premiumTextSecondary,
      ),
    );
  }
}

class _RetryState extends StatelessWidget {
  const _RetryState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Tentar novamente'),
      ),
    );
  }
}
