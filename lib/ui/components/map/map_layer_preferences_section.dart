import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design/map_pin_appearance.dart';
import '../../../core/services/local_geotiff_service.dart';
import '../../../core/state/hidden_occurrence_categories_state.dart';
import '../../../core/state/map_long_press_hand_enabled.dart';
import '../../../core/state/map_pin_icon_style.dart';
import '../../../core/state/map_state.dart';
import '../../../modules/consultoria/occurrences/domain/occurrence.dart';
import '../../../modules/consultoria/occurrences/presentation/widgets/occurrence_category_icon.dart';
import 'occurrence_category_map_filter.dart';

/// Ajustes de mapa que se fazem uma vez. A ficha do mapa não mostra mais isto.
class MapLayerPreferencesSection extends ConsumerWidget {
  const MapLayerPreferencesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showPins = ref.watch(showMarkersProvider);
    final showCases = ref.watch(showMarketingCasesProvider);
    final longPressHand = ref.watch(mapLongPressHandEnabledProvider);
    final labels = ref.watch(mapSatelliteLabelsEnabledProvider);
    final borders = ref.watch(mapStateBoundariesEnabledProvider);
    final wms = ref.watch(externalWmsLayerProvider);
    final raster = ref.watch(externalRasterLayerProvider);

    return Column(
      children: [
        SwitchListTile(
          key: const Key('map_settings_show_pins'),
          title: const Text('Pinos no mapa'),
          subtitle: Text(
            showPins
                ? 'Mostra marcadores de talhões, ocorrências e outros pinos.'
                : 'Oculta todos os pinos sobre o mapa.',
          ),
          value: showPins,
          onChanged: (enabled) {
            HapticFeedback.selectionClick();
            ref.read(showMarkersProvider.notifier).setEnabled(enabled);
          },
        ),
        const _OccurrenceCategoryMapFilter(),
        const _PinIconStylePicker(),
        SwitchListTile(
          key: const Key('map_settings_show_marketing_cases'),
          title: const Text('Cases de sucesso'),
          subtitle: Text(
            showCases
                ? 'Mostra os cartões de case no mapa.'
                : 'Oculta os cases e deixa as ocorrências.',
          ),
          value: showCases,
          onChanged: (enabled) {
            HapticFeedback.selectionClick();
            ref.read(showMarketingCasesProvider.notifier).setEnabled(enabled);
          },
        ),
        SwitchListTile(
          key: const Key('map_settings_long_press_hand'),
          title: const Text('Dica de toque no mapa'),
          subtitle: Text(
            longPressHand
                ? 'Mostra a mãozinha em área livre: toque e segure para registrar ocorrência.'
                : 'A mãozinha fica oculta; o toque longo no mapa continua funcionando.',
          ),
          value: longPressHand,
          onChanged: (enabled) {
            HapticFeedback.selectionClick();
            ref
                .read(mapLongPressHandEnabledProvider.notifier)
                .setEnabled(enabled);
          },
        ),
        SwitchListTile(
          title: const Text('Nomes e estradas'),
          subtitle: Text(
            labels
                ? 'Mostra cidades, estradas e contexto sobre o satélite.'
                : 'Satélite puro, sem labels.',
          ),
          value: labels,
          onChanged: (enabled) {
            HapticFeedback.selectionClick();
            ref
                .read(mapSatelliteLabelsEnabledProvider.notifier)
                .setEnabled(enabled);
          },
        ),
        SwitchListTile(
          title: const Text('Divisas estaduais'),
          subtitle: Text(
            borders
                ? 'Limites das UFs (IBGE) e município do centro do mapa.'
                : 'Oculta as fronteiras estaduais e o município no mapa.',
          ),
          value: borders,
          onChanged: (enabled) {
            HapticFeedback.selectionClick();
            ref
                .read(mapStateBoundariesEnabledProvider.notifier)
                .setEnabled(enabled);
          },
        ),
        SwitchListTile(
          title: const Text('WMS Externa'),
          subtitle: Text(
            wms.enabled
                ? 'Ative somente se você tiver a URL de um servidor WMS.'
                : 'Desativada: o mapa usa apenas as camadas padrão do SoloForte. '
                      'Ative somente se você tiver a URL de um servidor WMS.',
          ),
          value: wms.enabled,
          onChanged: (enabled) {
            ref
                .read(externalWmsLayerProvider.notifier)
                .update(wms.copyWith(enabled: enabled));
          },
        ),
        ListTile(
          title: const Text('Configurar WMS'),
          subtitle: Text(
            wms.layers.isEmpty ? 'URL do servidor' : 'Ativa: ${wms.layers}',
          ),
          onTap: () => showMapWmsConfigDialog(context, ref, wms),
        ),
        SwitchListTile(
          title: const Text('Raster Custom (XYZ/GeoTIFF)'),
          subtitle: const Text(
            'Desativado: nenhuma imagem extra é exibida. Ative para '
            'importar ortofoto, GeoTIFF ou tiles XYZ configurados.',
          ),
          value: raster.enabled,
          onChanged: (enabled) {
            ref
                .read(externalRasterLayerProvider.notifier)
                .update(raster.copyWith(enabled: enabled));
          },
        ),
        ListTile(
          title: const Text('Configurar Raster'),
          subtitle: Text(
            raster.enabled ? 'GeoTIFF' : 'Toque para definir a fonte',
          ),
          onTap: () => showMapRasterConfigDialog(context, ref, raster),
        ),
      ],
    );
  }
}

/// Categorias de ocorrência visíveis no mapa. Ligado = aparece.
class _OccurrenceCategoryMapFilter extends ConsumerWidget {
  const _OccurrenceCategoryMapFilter();

  static const _categories = OccurrenceCategory.values;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(hiddenOccurrenceCategoriesProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Categorias no mapa', style: theme.textTheme.bodyLarge),
              const SizedBox(height: 4),
              Text(
                hidden.isEmpty
                    ? 'Mostra todas as categorias de ocorrência.'
                    : 'Algumas categorias estão ocultas no mapa.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        for (final category in _categories)
          SwitchListTile(
            key: Key(
              'map_settings_occurrence_category_${occurrenceCategoryStorageKey(category)}',
            ),
            title: Text(category.label),
            value: !hidden.contains(occurrenceCategoryStorageKey(category)),
            onChanged: (visible) {
              HapticFeedback.selectionClick();
              final key = occurrenceCategoryStorageKey(category);
              final notifier = ref.read(
                hiddenOccurrenceCategoriesProvider.notifier,
              );
              if (visible) {
                notifier.show(key);
              } else {
                notifier.hide(key);
              }
            },
          ),
        if (hidden.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('map_settings_occurrence_categories_show_all'),
              onPressed: () {
                HapticFeedback.selectionClick();
                ref.read(hiddenOccurrenceCategoriesProvider.notifier).showAll();
              },
              child: const Text('Mostrar todas'),
            ),
          ),
      ],
    );
  }
}

/// Três estilos lado a lado, cada um com a prévia dos próprios pinos.
class _PinIconStylePicker extends ConsumerWidget {
  const _PinIconStylePicker();

  static const _preview = [
    OccurrenceCategory.doenca,
    OccurrenceCategory.insetos,
    OccurrenceCategory.agua,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(mapPinIconStylePreferenceProvider);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Ícones dos pinos', style: theme.textTheme.bodyLarge),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final style in MapPinIconStyle.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Semantics(
                      button: true,
                      selected: style == selected,
                      child: InkWell(
                        key: Key('map_settings_pin_style_${style.name}'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(mapPinIconStylePreferenceProvider.notifier)
                              .select(style);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: style == selected
                                  ? theme.colorScheme.primary
                                  : theme.dividerColor,
                              width: style == selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              MapPinAppearance(
                                style: style,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final category in _preview)
                                      _PreviewDot(category: category),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                style.label,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: style == selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PreviewDot extends StatelessWidget {
  const _PreviewDot({required this.category});

  final OccurrenceCategory category;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: category.markerColor,
        shape: BoxShape.circle,
      ),
      child: OccurrenceCategoryIcon(
        category: category.name,
        size: 13,
        color: Colors.white,
      ),
    );
  }
}

Future<void> showMapWmsConfigDialog(
  BuildContext context,
  WidgetRef ref,
  ExternalWmsLayerConfig current,
) async {
  final urlController = TextEditingController(text: current.baseUrl);
  final layersController = TextEditingController(text: current.layers);
  final formatController = TextEditingController(text: current.format);
  final versionController = TextEditingController(text: current.version);
  final crsController = TextEditingController(text: current.crs);

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Configurar WMS'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlController,
              decoration: const InputDecoration(labelText: 'Base URL WMS'),
            ),
            TextField(
              controller: layersController,
              decoration: const InputDecoration(labelText: 'Layers'),
            ),
            TextField(
              controller: formatController,
              decoration: const InputDecoration(labelText: 'Format'),
            ),
            TextField(
              controller: versionController,
              decoration: const InputDecoration(labelText: 'Version'),
            ),
            TextField(
              controller: crsController,
              decoration: const InputDecoration(labelText: 'CRS/SRS'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            ref
                .read(externalWmsLayerProvider.notifier)
                .update(
                  current.copyWith(
                    baseUrl: urlController.text.trim(),
                    layers: layersController.text.trim(),
                    format: formatController.text.trim().isEmpty
                        ? 'image/png'
                        : formatController.text.trim(),
                    version: versionController.text.trim().isEmpty
                        ? '1.1.1'
                        : versionController.text.trim(),
                    crs: crsController.text.trim().isEmpty
                        ? 'EPSG:3857'
                        : crsController.text.trim(),
                  ),
                );
            Navigator.of(ctx).pop();
          },
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
}

Future<void> showMapRasterConfigDialog(
  BuildContext context,
  WidgetRef ref,
  ExternalRasterLayerConfig current,
) async {
  final urlController = TextEditingController(text: current.urlTemplate);
  final endpointController = TextEditingController(
    text: current.geoTiffTileEndpoint,
  );
  final opacityController = TextEditingController(
    text: current.opacity.toStringAsFixed(2),
  );
  var isGeoTiff = current.isGeoTiff;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Configurar Raster'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Fonte GeoTIFF (COG URL)'),
                value: isGeoTiff,
                onChanged: (v) => setLocal(() => isGeoTiff = v),
              ),
              TextField(
                controller: urlController,
                decoration: InputDecoration(
                  labelText: isGeoTiff
                      ? 'URL do GeoTIFF/COG'
                      : 'URL Template ({z}/{x}/{y})',
                ),
              ),
              if (isGeoTiff)
                TextField(
                  controller: endpointController,
                  decoration: const InputDecoration(
                    labelText: 'Endpoint tiles (ex.: https://titiler.xyz)',
                  ),
                ),
              TextField(
                controller: opacityController,
                decoration: const InputDecoration(labelText: 'Opacidade 0-1'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _importLocalGeoTiff(ctx, ref, current),
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Importar GeoTIFF local'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              final opacity = double.tryParse(opacityController.text) ?? 0.75;
              final navigator = Navigator.of(ctx);
              await const LocalGeoTiffService().deleteImportedOverlay(
                current.localPngPath,
              );
              ref
                  .read(externalRasterLayerProvider.notifier)
                  .update(
                    current.copyWith(
                      urlTemplate: urlController.text.trim(),
                      opacity: opacity.clamp(0.05, 1.0),
                      isGeoTiff: isGeoTiff,
                      geoTiffTileEndpoint:
                          endpointController.text.trim().isEmpty
                          ? 'https://titiler.xyz'
                          : endpointController.text.trim(),
                      clearLocalGeoTiff: true,
                    ),
                  );
              navigator.pop();
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _importLocalGeoTiff(
  BuildContext context,
  WidgetRef ref,
  ExternalRasterLayerConfig current,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['tif', 'tiff'],
  );
  final path = result?.files.single.path;
  if (path == null) return;

  try {
    final imported = await const LocalGeoTiffService().importFile(path);
    await const LocalGeoTiffService().deleteImportedOverlay(
      current.localPngPath,
    );
    ref
        .read(externalRasterLayerProvider.notifier)
        .update(
          current.copyWith(
            enabled: true,
            localPngPath: imported.pngPath,
            localSouth: imported.south,
            localWest: imported.west,
            localNorth: imported.north,
            localEast: imported.east,
          ),
        );
    if (!context.mounted) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(content: Text('GeoTIFF local importado com sucesso.')),
    );
  } on LocalGeoTiffException catch (e) {
    if (!context.mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}
