import 'package:soloforte_app/core/contracts/i_shared_consultant_cadastro_writer.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'producer_link_models.dart';
import 'producer_linked_client_read.dart';

/// Lê o vínculo e pede à consultoria para gravar o cadastro. ADR-079.
class SharedConsultantCadastroMaterializer {
  SharedConsultantCadastroMaterializer({
    required SupabaseClient client,
    required ISharedConsultantCadastroWriter writer,
    Future<bool> Function()? isConsultor,
  }) : _client = client,
       _writer = writer,
       _isConsultor = isConsultor;

  final SupabaseClient _client;
  final ISharedConsultantCadastroWriter _writer;
  final Future<bool> Function()? _isConsultor;

  Future<void> materializeAfterAccept(
    ProducerClientLink link, {
    required Set<String> occurrenceEligibleClientIds,
  }) async {
    try {
      await materializeLink(
        link,
        occurrencesAllowed: occurrenceEligibleClientIds.contains(link.clientId),
      );
    } catch (_) {}
  }

  Future<void> markLeftIfConsultor(String sourceClientId) async {
    if (!await _loggedInAsConsultor()) return;
    await _writer.markLeft(sourceClientId);
  }

  Future<void> materializeLink(
    ProducerClientLink link, {
    required bool occurrencesAllowed,
  }) async {
    if (!await _loggedInAsConsultor()) return;
    final sourceId = link.clientId.trim();
    if (sourceId.isEmpty) return;
    if (await _writer.alreadyMaterialized(sourceId)) return;

    final clientRow = await _readCadastro(sourceId);
    if (clientRow == null) return;

    final share = link.share;
    final farms = share.farms || share.fields
        ? await _readFarms(sourceId)
        : const <Map<String, dynamic>>[];
    final fields = share.fields
        ? await _readFields(farms)
        : const <Map<String, dynamic>>[];
    final culturas = share.farms || share.fields
        ? await _readCulturas(sourceId)
        : const <Map<String, dynamic>>[];
    final drawings = share.fields
        ? await _readDrawings(sourceId)
        : const <Map<String, dynamic>>[];
    final occurrences = share.occurrences && occurrencesAllowed
        ? await _readOccurrences(sourceId, fields)
        : const <Map<String, dynamic>>[];
    final reports = share.reports
        ? await _readReports(sourceId)
        : const <Map<String, dynamic>>[];

    await _writer.materialize(
      SharedConsultantCadastroPayload(
        sourceClientId: sourceId,
        sourceConsultorUserId: link.consultorUserId,
        receiverUserId: LocalSessionIdentity.resolveUserId(),
        sharedByName: linkedTextOrNull(clientRow['compartilhado_por']),
        linkId: link.id,
        shareFarms: share.farms,
        shareFields: share.fields,
        shareOccurrences: share.occurrences && occurrencesAllowed,
        shareReports: share.reports,
        client: stripPerfil(clientRow),
        farms: farms,
        fields: fields,
        culturas: culturas,
        drawings: drawings,
        occurrences: occurrences,
        reports: reports,
      ),
    );
  }

  Future<void> materializeActiveLinks(
    Iterable<ProducerClientLink> links, {
    required Set<String> occurrenceEligibleClientIds,
  }) async {
    if (!await _loggedInAsConsultor()) return;
    for (final link in links) {
      try {
        await materializeLink(
          link,
          occurrencesAllowed: occurrenceEligibleClientIds.contains(
            link.clientId,
          ),
        );
      } catch (_) {}
    }
  }

  Future<bool> _loggedInAsConsultor() async {
    final override = _isConsultor;
    if (override != null) return override();
    final userId = LocalSessionIdentity.resolveUserId();
    if (userId.isEmpty) return false;
    try {
      final perfil = await _client
          .from('perfis')
          .select('role')
          .eq('id', userId)
          .maybeSingle();
      final role = (perfil?['role'] as String?)?.trim().toLowerCase();
      return role == 'consultor';
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> _readCadastro(String clientId) async {
    try {
      final rows = await fetchSharedConsultantCadastroRows(_client, clientId);
      if (rows.isEmpty) return null;
      final row = Map<String, dynamic>.from(rows.first as Map);
      // Sem a função nova, a leitura antiga não traz o cadastro completo.
      if (!row.containsKey('observacoes') &&
          !row.containsKey('area_total') &&
          !row.containsKey('foto_path')) {
        return null;
      }
      return stripPerfil(row);
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _readFarms(String clientId) async {
    try {
      final rows = await _client
          .from('farms')
          .select()
          .eq('cliente_id', clientId)
          .isFilter('deleted_at', null);
      return _maps(rows);
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _readFields(
    List<Map<String, dynamic>> farms,
  ) async {
    final farmIds = [
      for (final farm in farms)
        if ((farm['id'] as String?)?.trim().isNotEmpty == true)
          farm['id'] as String,
    ];
    if (farmIds.isEmpty) return const [];
    try {
      final rows = await _client
          .from('fields')
          .select()
          .inFilter('fazenda_id', farmIds)
          .isFilter('deleted_at', null);
      return _maps(rows);
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _readCulturas(String clientId) async {
    try {
      final rows = await _client
          .from('client_culturas')
          .select()
          .eq('client_id', clientId);
      return _maps(rows);
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _readDrawings(String clientId) async {
    try {
      final rows = await _client
          .from('drawings')
          .select(
            'id, geometry, properties, deleted_at, created_at, updated_at',
          )
          .eq('properties->>cliente_id', clientId);
      return [
        for (final row in _maps(rows))
          if (row['deleted_at'] == null) row,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _readOccurrences(
    String clientId,
    List<Map<String, dynamic>> fields,
  ) async {
    try {
      final byClient = await _client
          .from('occurrences')
          .select(kLinkedOccurrenceColumns)
          .eq('client_id', clientId)
          .isFilter('deleted_at', null);
      final rows = _maps(byClient);
      if (rows.isNotEmpty) return rows;
      final fieldIds = [
        for (final field in fields)
          if ((field['id'] as String?)?.trim().isNotEmpty == true)
            field['id'] as String,
      ];
      if (fieldIds.isEmpty) return const [];
      final byField = await _client
          .from('occurrences')
          .select(kLinkedOccurrenceColumns)
          .inFilter('field_id', fieldIds)
          .isFilter('deleted_at', null);
      return _maps(byField);
    } catch (_) {
      return const [];
    }
  }

  Future<List<Map<String, dynamic>>> _readReports(String clientId) async {
    try {
      final rows = await _client
          .from('relatorios_v2')
          .select()
          .eq('client_id', clientId)
          .isFilter('deleted_at', null);
      return _maps(rows);
    } catch (_) {
      return const [];
    }
  }

  static Map<String, dynamic> stripPerfil(Map<String, dynamic> row) {
    final clean = Map<String, dynamic>.from(row);
    clean.removeWhere((key, _) => key.startsWith('perfil_'));
    return clean;
  }

  static List<Map<String, dynamic>> _maps(Object? rows) {
    return [
      for (final row in rows as List? ?? const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }
}
