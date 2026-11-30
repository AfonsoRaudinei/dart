import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/field_geometry_export.dart';
import 'package:soloforte_app/ui/theme/premium/design_tokens.dart';

import 'providers/field_providers.dart';

export 'package:soloforte_app/core/ui/field_geometry_export.dart';

/// Na mesma linha de “Baixar mapa”. Compartilha os polígonos da fazenda.
class FarmGeometryExportButton extends StatelessWidget {
  const FarmGeometryExportButton({
    super.key,
    required this.documentName,
    required this.fields,
  });

  final String documentName;
  final List<FarmLinkedFieldSummary>? fields;

  @override
  Widget build(BuildContext context) {
    final list = fields ?? const <FarmLinkedFieldSummary>[];
    final enabled = list.any(
      (field) => canOfferFieldGeometryExport(
        geojson: field.geojson,
        vertexCount: field.vertices.length,
      ),
    );
    final color = enabled ? PremiumTokens.brandGreenAccessible : Colors.grey;

    return TextButton.icon(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      onPressed: enabled
          ? () => exportFieldGeometries(
              context: context,
              documentName: documentName,
              items: [
                for (final field in list)
                  FarmGeometryExportItem(
                    name: field.name,
                    areaHa: field.areaHa,
                    geojson: field.geojson,
                  ),
              ],
            )
          : null,
      icon: Icon(Icons.ios_share_outlined, color: color),
      label: Text(
        'Exportar KML',
        style: TextStyle(color: color, fontWeight: FontWeight.bold),
      ),
    );
  }
}
