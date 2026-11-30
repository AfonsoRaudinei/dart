part of 'producer_property_screen.dart';

void _openLinkedField(
  BuildContext context,
  ProducerOwnFarm farm,
  ProducerOwnField field, {
  bool ndvi = false,
}) {
  final clientId = farm.sourceClientId?.trim() ?? '';
  context.go(
    Uri(
      path: AppRoutes.map,
      queryParameters: {
        'modo': 'vinculo',
        'drawingId': field.id,
        'fazendaId': farm.id,
        if (clientId.isNotEmpty) 'clienteId': clientId,
        if (ndvi) 'ndvi': '1',
      },
    ).toString(),
  );
}

String _fieldCountLabel(int count) {
  if (count == 0) return 'Sem talhões';
  if (count == 1) return '1 talhão';
  return '$count talhões';
}

/// Card de fazenda que abre e fecha. O resumo (área e quantidade de
/// talhões) fica visível com o card fechado.
class _FarmCard extends ConsumerStatefulWidget {
  const _FarmCard({
    required this.farm,
    required this.areaHa,
    required this.initiallyExpanded,
    required this.children,
    this.actions = const [],
  });

  final ProducerOwnFarm farm;
  final double areaHa;
  final bool initiallyExpanded;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  ConsumerState<_FarmCard> createState() => _FarmCardState();
}

class _FarmCardState extends ConsumerState<_FarmCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final farm = widget.farm;
    final areaUnit = ref.watch(areaDisplayUnitProvider);
    final location = [
      farm.city,
      farm.state,
    ].where((value) => value.trim().isNotEmpty).join(' - ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PremiumCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const PremiumIconSquare(
                          icon: Icons.agriculture_outlined,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                farm.name,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: context.premiumTextPrimary,
                                ),
                              ),
                              if (location.isNotEmpty) _Caption(location),
                            ],
                          ),
                        ),
                        ...widget.actions,
                        Icon(
                          _expanded ? Icons.expand_less : Icons.expand_more,
                          color: context.premiumTextTertiary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          formatAreaFromHectares(widget.areaHa, areaUnit),
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.4,
                            color: context.premiumTextPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: context.themeAccent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              PremiumTokens.borderRadiusSm,
                            ),
                          ),
                          child: Text(
                            _fieldCountLabel(farm.fields.length),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: context.premiumTextPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: widget.children,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fazenda liberada pelo consultor: somente leitura.
class _LinkedFarmTile extends StatelessWidget {
  const _LinkedFarmTile({
    super.key,
    required this.farm,
    required this.initiallyExpanded,
  });

  final ProducerOwnFarm farm;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final fieldsAreaHa = farm.fields.fold<double>(
      0,
      (total, field) => total + field.areaHa,
    );

    return _FarmCard(
      farm: farm,
      areaHa: fieldsAreaHa > 0 ? fieldsAreaHa : farm.areaHa,
      initiallyExpanded: initiallyExpanded,
      children: [
        if (farm.fields.isEmpty)
          const _MutedText('Nenhum talhão liberado.')
        else
          ...farm.fields.map(
            (field) => _LinkedFieldTile(
              key: ValueKey(field.id),
              farm: farm,
              field: field,
            ),
          ),
        if (!farm.fields.any((field) => field.hasGeometry))
          TextButton.icon(
            onPressed: () => context.go(AppRoutes.map),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('Ver no mapa'),
          ),
      ],
    );
  }
}

/// Talhão do vínculo com o contorno sobre o satélite. Sem contorno
/// desenhável, vira uma linha simples.
class _LinkedFieldTile extends StatelessWidget {
  const _LinkedFieldTile({super.key, required this.farm, required this.field});

  final ProducerOwnFarm farm;
  final ProducerOwnField field;

  @override
  Widget build(BuildContext context) {
    final vertices = geoJsonOuterRingVertices(field.geometryJson);
    final onTap = field.hasGeometry
        ? () => _openLinkedField(context, farm, field)
        : null;

    if (vertices.length < 3) {
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.grid_view_outlined),
        title: Text(field.name),
        subtitle: Text(formatHectares(field.areaHa)),
        trailing: onTap == null ? null : const Icon(Icons.chevron_right),
        onTap: onTap,
      );
    }

    return TalhaoMapPreviewWidget(
      vertices: vertices,
      boundsVertices: geoJsonVerticesForBounds(field.geometryJson),
      nome: field.name,
      areaHa: field.areaHa,
      onTap: onTap,
      showFieldNameOnMap: true,
      actions: [
        _LabeledAction(
          'NDVI',
          IconButton(
            tooltip: 'Ver NDVI',
            icon: const Icon(Icons.grass_outlined, size: 20),
            onPressed: () => _openLinkedField(context, farm, field, ndvi: true),
          ),
        ),
        _LabeledAction(
          'Editar',
          IconButton(
            tooltip: 'Editar no mapa',
            icon: const Icon(Icons.edit_location_alt_outlined, size: 20),
            onPressed: onTap,
          ),
        ),
        _LabeledAction(
          'Exportar',
          IconButton(
            tooltip: 'Exportar KML',
            icon: const Icon(Icons.ios_share_outlined, size: 20),
            onPressed: () => exportFieldGeometries(
              context: context,
              documentName: field.name,
              items: [
                FarmGeometryExportItem(
                  name: field.name,
                  areaHa: field.areaHa,
                  geojson: field.geometryJson,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Ícone com o nome embaixo: sem legenda, o produtor não sabe o que faz.
class _LabeledAction extends StatelessWidget {
  const _LabeledAction(this.label, this.button);

  final String label;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        // A prévia do talhão tem fundo branco nos dois temas.
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF4B5563)),
        ),
      ],
    );
  }
}
