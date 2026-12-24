import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:soloforte_app/core/contracts/i_farm_lookup_provider.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup.dart';
import 'package:soloforte_app/core/contracts/i_field_lookup_provider.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';

import 'package:soloforte_app/core/domain/point_in_field_geometry.dart';

/// Fazenda e talhão onde o ponto da ocorrência está.
class OccurrenceLocationLabel {
  final String fieldId;
  final String? farmName;
  final String fieldName;
  final String? farmId;
  final String? clientId;

  const OccurrenceLocationLabel({
    required this.fieldId,
    required this.fieldName,
    this.farmName,
    this.farmId,
    this.clientId,
  });

  String get farmDisplay => _withPrefix('Fazenda', farmName ?? '');

  String get fieldDisplay => _withPrefix('Talhão', fieldName);

  /// `Fazenda X · Talhão Y`, ou só `Talhão Y` sem fazenda.
  String get display {
    final farm = farmName?.trim() ?? '';
    if (farm.isEmpty) return fieldDisplay;
    return '$farmDisplay · $fieldDisplay';
  }

  static String _withPrefix(String prefix, String name) {
    final trimmed = name.trim();
    if (trimmed.toLowerCase().startsWith(prefix.toLowerCase())) return trimmed;
    return '$prefix $trimmed';
  }
}

/// O que se sabe do ponto: talhão já vinculado (ou do prefill) e o pin.
typedef OccurrenceLocationQuery = ({
  String? fieldId,
  String? fazendaId,
  String? talhaoNome,
  String? clientId,
  double lat,
  double lng,
});

/// Com `fieldId` busca o talhão; sem ele, o menor talhão que contém o pin,
/// nunca o de outro cliente (ver [_fieldAtPin]).
/// Falha de lookup → null (a linha some, o formulário segue).
final occurrenceLocationProvider = FutureProvider.autoDispose
    .family<OccurrenceLocationLabel?, OccurrenceLocationQuery>((
      ref,
      query,
    ) async {
      try {
        final fields = ref.read(iFieldLookupProvider);
        final fieldId = query.fieldId?.trim() ?? '';
        FieldSummary? field;
        if (fieldId.isNotEmpty) {
          field = await fields.findById(fieldId);
        } else {
          field = await _fieldAtPin(ref, await fields.listAll(), query);
        }

        final resolvedId = field?.id ?? fieldId;
        final fieldName = _firstNonBlank(field?.name, query.talhaoNome);
        if (resolvedId.isEmpty || fieldName == null) return null;

        final farmId = _firstNonBlank(field?.farmId, query.fazendaId);
        final farm = farmId == null
            ? null
            : await ref.read(iFarmLookupProvider).findById(farmId);
        final fieldClient = field?.clientId?.trim() ?? '';
        // Fazenda órfã e talhão sem cliente: o ponto não conta como vinculado.
        if (farmId != null && farm == null && fieldClient.isEmpty) {
          return null;
        }
        return OccurrenceLocationLabel(
          fieldId: resolvedId,
          fieldName: fieldName,
          farmName: _firstNonBlank(farm?.name, null),
          farmId: farm == null ? null : farmId,
          clientId: _firstNonBlank(field?.clientId, farm?.clientId),
        );
      } catch (error) {
        AppLogger.warning(
          'local da ocorrência não resolvido',
          tag: 'Occurrence',
          error: error,
        );
        return null;
      }
    });

/// Com cliente escolhido: primeiro os talhões dele; sem nenhum, os sem dono.
/// Nunca o de outro cliente, porque o vínculo é gravado.
/// Sem cliente: só vincula quando o ponto não é disputado por dois donos.
Future<FieldSummary?> _fieldAtPin(
  Ref ref,
  List<FieldSummary> all,
  OccurrenceLocationQuery query,
) async {
  final farms = ref.read(iFarmLookupProvider);
  final clientId = query.clientId?.trim() ?? '';
  final own = <FieldSummary>[];
  final unowned = <FieldSummary>[];
  final others = <String, List<FieldSummary>>{};
  for (final field in all) {
    if (!pointInFieldGeometry(field.geometry, lat: query.lat, lng: query.lng)) {
      continue;
    }
    var owner = field.clientId?.trim() ?? '';
    if (owner.isEmpty && field.farmId.trim().isNotEmpty) {
      owner = (await farms.findById(field.farmId))?.clientId ?? '';
    }
    if (owner.isEmpty) {
      unowned.add(field);
    } else if (owner == clientId) {
      own.add(field);
    } else {
      others.putIfAbsent(owner, () => []).add(field);
    }
  }
  final List<FieldSummary> candidates;
  if (own.isNotEmpty) {
    candidates = own;
  } else if (clientId.isEmpty && others.length == 1) {
    candidates = others.values.single;
  } else if (clientId.isEmpty && others.length > 1) {
    candidates = const [];
  } else {
    candidates = unowned;
  }
  return smallestFieldAt(candidates, lat: query.lat, lng: query.lng);
}

String? _firstNonBlank(String? a, String? b) {
  for (final value in [a, b]) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
  }
  return null;
}
