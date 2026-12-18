import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/session/local_session_identity.dart';
import 'producer_link_models.dart';
import 'producer_linked_client_read.dart';

/// Nome e saída do vínculo, fora da leitura de fazendas e talhões.
class ProducerLinkIdentity {
  const ProducerLinkIdentity._();

  static const _table = 'producer_client_links';

  /// Nome genérico quando o cadastro ainda não chegou. Não substitui um nome real.
  static const placeholderName = 'Produtor';

  static String? realLinkedClientName(String? name) {
    final text = name?.trim() ?? '';
    if (text.isEmpty || text == placeholderName) return null;
    return text;
  }

  /// Lê as áreas. Se a rede falhar, devolve lista vazia e o chamador fica com o nome.
  static Future<List<ProducerLinkedFarm>> readFarmsOrEmpty(
    Future<List<ProducerLinkedFarm>> Function() load,
  ) async {
    try {
      return await load();
    } catch (_) {
      return const [];
    }
  }

  static ProducerLinkedClient assembleLinkedClient({
    required ProducerClientLink link,
    required Map<String, dynamic> row,
    List<ProducerLinkedFarm> farms = const [],
    List<ProducerLinkedReport> reports = const [],
    List<ProducerLinkedOccurrence> occurrences = const [],
    bool occurrencesHeldByPlan = false,
  }) {
    // perfil_* nunca entra no retrato do vínculo. ADR-079.
    final name =
        linkedTextOrNull(row['nome']) ??
        linkedTextOrNull(row['name']) ??
        placeholderName;
    return ProducerLinkedClient(
      link: link,
      name: name,
      phone: linkedTextOrNull(row['telefone'] ?? row['phone']),
      email: linkedTextOrNull(row['email']),
      city: linkedTextOrNull(row['cidade'] ?? row['city']),
      state: linkedTextOrNull(row['uf'] ?? row['state']),
      farms: farms,
      reports: reports,
      occurrences: occurrences,
      occurrencesHeldByPlan: occurrencesHeldByPlan,
      document: linkedTextOrNull(row['documento']),
      sharedBy: linkedTextOrNull(row['compartilhado_por']),
    );
  }

  /// Retrato gravado em `producer_client_links.identity_json`.
  @visibleForTesting
  static String? identityJsonOf(ProducerLinkedClient client) {
    if (realLinkedClientName(client.name) == null) return null;
    return jsonEncode({
      'nome': client.name,
      'telefone': client.phone,
      'email': client.email,
      'cidade': client.city,
      'uf': client.state,
      'documento': client.document,
      'compartilhado_por': client.sharedBy,
    });
  }

  @visibleForTesting
  static ProducerLinkedClient? clientFromIdentityJson({
    required ProducerClientLink link,
    required String? json,
  }) {
    final raw = json?.trim() ?? '';
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final client = assembleLinkedClient(
        link: link,
        row: Map<String, dynamic>.from(decoded),
      );
      if (realLinkedClientName(client.name) == null) return null;
      return client;
    } catch (_) {
      return null;
    }
  }

  /// O remoto ganha. O retrato só entra no que o remoto perdeu — sobretudo o nome.
  @visibleForTesting
  static ProducerLinkedClient applyKnownIdentity(
    ProducerLinkedClient incoming,
    ProducerLinkedClient? known,
  ) {
    if (known == null) return incoming;
    final name =
        realLinkedClientName(incoming.name) ??
        realLinkedClientName(known.name) ??
        incoming.name;
    final phone = linkedTextOrNull(incoming.phone) ?? known.phone;
    final email = linkedTextOrNull(incoming.email) ?? known.email;
    final city = linkedTextOrNull(incoming.city) ?? known.city;
    final state = linkedTextOrNull(incoming.state) ?? known.state;
    final document = linkedTextOrNull(incoming.document) ?? known.document;
    final sharedBy = linkedTextOrNull(incoming.sharedBy) ?? known.sharedBy;
    if (name == incoming.name &&
        phone == incoming.phone &&
        email == incoming.email &&
        city == incoming.city &&
        state == incoming.state &&
        document == incoming.document &&
        sharedBy == incoming.sharedBy) {
      return incoming;
    }
    return ProducerLinkedClient(
      link: incoming.link,
      name: name,
      phone: phone,
      email: email,
      city: city,
      state: state,
      farms: incoming.farms,
      reports: incoming.reports,
      occurrences: incoming.occurrences,
      occurrencesHeldByPlan: incoming.occurrencesHeldByPlan,
      document: document,
      sharedBy: sharedBy,
    );
  }

  /// Sem linha remota, o retrato mantém o produtor na lista.
  @visibleForTesting
  static ProducerLinkedClient? resolveLinkedClient({
    required ProducerClientLink link,
    ProducerLinkedClient? remote,
    ProducerLinkedClient? cached,
    ProducerLinkedClient? localFallback,
  }) {
    if (remote != null) return applyKnownIdentity(remote, cached);
    if (cached != null) {
      return ProducerLinkedClient(
        link: link,
        name: cached.name,
        phone: cached.phone,
        email: cached.email,
        city: cached.city,
        state: cached.state,
        farms: localFallback?.farms ?? const [],
        reports: const [],
        occurrencesHeldByPlan: cached.occurrencesHeldByPlan,
        document: cached.document,
        sharedBy: cached.sharedBy,
      );
    }
    return localFallback;
  }

  static Future<ProducerLinkedClient?> load({
    required ProducerClientLink link,
    required Future<ProducerLinkedClient?> Function() readRemote,
    required Future<ProducerLinkedClient> Function() readLocal,
    required Future<ProducerLinkedClient> Function(ProducerLinkedClient client)
    finish,
    required Future<Database> database,
  }) async {
    ProducerLinkedClient? remote;
    try {
      remote = await readRemote();
    } catch (_) {
      remote = null;
    }
    final db = await database;
    final client = resolveLinkedClient(
      link: link,
      remote: remote,
      cached: await readCached(db, link),
      localFallback: remote == null ? await readLocal() : null,
    );
    if (client == null) return null;
    await remember(db, link, client);
    return finish(client);
  }

  static Future<ProducerLinkedClient?> readCached(
    Database db,
    ProducerClientLink link,
  ) async {
    try {
      final rows = await db.query(
        _table,
        columns: ['identity_json'],
        where: 'id = ?',
        whereArgs: [link.id],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return clientFromIdentityJson(
        link: link,
        json: rows.first['identity_json'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> remember(
    Database db,
    ProducerClientLink link,
    ProducerLinkedClient client,
  ) async {
    final encoded = identityJsonOf(client);
    if (encoded == null) return;
    try {
      await db.update(
        _table,
        {'identity_json': encoded},
        where: 'id = ?',
        whereArgs: [link.id],
      );
    } catch (_) {}
  }

  /// Copia o retrato já gravado para o `replace` não apagar o nome.
  static Future<void> keepIdentityColumn(
    Database db,
    String linkId,
    Map<String, dynamic> data,
  ) async {
    try {
      final existing = await db.query(
        _table,
        columns: ['identity_json'],
        where: 'id = ?',
        whereArgs: [linkId],
        limit: 1,
      );
      data['identity_json'] = existing.isEmpty
          ? null
          : existing.first['identity_json'];
    } catch (_) {}
  }

  static String mapCreateInviteError(PostgrestException error) {
    final code = (error.code ?? '').trim();
    final message = error.message.toLowerCase();
    if (code == '42501' || message.contains('row-level security')) {
      return 'Sem permissão para gerar o convite. Confirme que o cliente está sincronizado e que sua conta é de consultor.';
    }
    if (code == '23503' || message.contains('foreign key')) {
      return 'Cliente ainda não sincronizado com a nuvem. Toque em Sincronizar no menu e tente novamente.';
    }
    if (code == '23505' || message.contains('duplicate')) {
      return 'Já existe um convite pendente semelhante. Gere um novo token em instantes.';
    }
    if (message.contains('jwt') || message.contains('not authenticated')) {
      return 'Sessão expirada. Faça login novamente para gerar o token.';
    }
    return 'Não foi possível gerar o convite agora. Verifique a conexão e tente novamente.';
  }

  static String mapAcceptTokenError(PostgrestException error) {
    final details = (error.details ?? '').toString().toLowerCase();
    final message = error.message.toLowerCase();
    final combined = '$message $details';
    if (combined.contains('producer_role_required') ||
        combined.contains('share_role_required')) {
      return 'Esta conta precisa ser de produtor ou consultor para aceitar o convite.';
    }
    if (combined.contains('not_authenticated')) {
      return 'Sessão expirada. Faça login novamente e tente outra vez.';
    }
    if (combined.contains('self_link_not_allowed')) {
      return 'Este convite foi gerado pela mesma conta. Use a conta do produtor.';
    }
    if (combined.contains('invalid_or_expired_token')) {
      return 'Token inválido, expirado ou já utilizado.';
    }
    if (message.contains('jwt') || message.contains('not authenticated')) {
      return 'Sessão expirada. Faça login novamente e tente outra vez.';
    }
    return 'Não foi possível vincular agora. Verifique o código e a conexão.';
  }

  /// Convites aceitos. O dono do convite não entra.
  static List<ProducerClientLink> receivedLinksOf({
    required String userId,
    required Iterable<ProducerClientLink> links,
  }) {
    final id = userId.trim();
    return [
      for (final link in links)
        if (id.isNotEmpty &&
            link.status == 'active' &&
            (link.producerUserId ?? '').trim() == id &&
            link.consultorUserId.trim() != id)
          link,
    ];
  }

  static String mapLeaveLinkError(PostgrestException error) {
    final details = (error.details ?? '').toString().toLowerCase();
    final message = error.message.toLowerCase();
    final combined = '$message $details';
    if (combined.contains('not_authenticated') || combined.contains('jwt')) {
      return 'Sessão expirada. Faça login novamente e tente outra vez.';
    }
    if (combined.contains('link_not_found')) {
      return 'Este compartilhamento já não está na sua conta.';
    }
    return 'Não foi possível sair da lista. Tente de novo.';
  }

  static Future<void> revokeLocal(Database db, ProducerClientLink link) async {
    try {
      await db.update(
        _table,
        {
          'status': 'revoked',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [link.id],
      );
      final userId = LocalSessionIdentity.resolveUserId();
      await deleteLinkedMirrorRows(db, link.clientId, userId);
    } catch (_) {}
  }

  /// Apaga só a cópia `vinc_` deste cliente na sessão atual. O desenho do dono fica.
  @visibleForTesting
  static Future<void> deleteLinkedMirrorRows(
    Database db,
    String clientId,
    String scopedUserId,
  ) async {
    final id = clientId.trim();
    final userId = scopedUserId.trim();
    if (id.isEmpty || userId.isEmpty) return;
    const subtipo = 'vinculo_leitura';
    final rows = await db.query(
      'drawings',
      columns: ['id'],
      where: 'subtipo = ? AND cliente_id = ? AND user_id = ?',
      whereArgs: [subtipo, id, userId],
    );
    final mirrorIds = <String>{};
    for (final row in rows) {
      final drawingId = (row['id'] as String?)?.trim() ?? '';
      if (drawingId.isEmpty) continue;
      final source = drawingId.startsWith('vinc_')
          ? drawingId.substring('vinc_'.length)
          : drawingId;
      if (source.isEmpty) continue;
      mirrorIds.add('vinc_$source');
    }
    await db.delete(
      'drawings',
      where: 'subtipo = ? AND cliente_id = ? AND user_id = ?',
      whereArgs: [subtipo, id, userId],
    );
    for (final mirrorId in mirrorIds) {
      await db.delete(
        'drawings',
        where: '(id = ? OR id GLOB ?) AND subtipo = ? AND user_id = ?',
        whereArgs: [mirrorId, '${mirrorId}__parte_*', subtipo, userId],
      );
    }
  }
}
