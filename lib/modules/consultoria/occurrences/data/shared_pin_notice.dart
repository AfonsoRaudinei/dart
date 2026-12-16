import 'dart:convert';

import 'package:soloforte_app/core/infra/preferences_service.dart';
import 'package:soloforte_app/core/services/notification_service.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';

/// Preferências do aviso local de pin compartilhado (ADR-071).
const sharedPinNoticeReadyKey = 'shared_pin_notice_ready';
const sharedPinAnnouncedIdsKey = 'shared_pin_announced_ids';

const sharedPinNoticeOne = 'Chegou um ponto novo no mapa.';
const sharedPinNoticeMany = 'Chegaram pontos novos no mapa.';

/// Chegada de ocorrência no pull. A própria conta e a apagada não anunciam.
class SharedPinArrival {
  const SharedPinArrival({
    required this.remoteId,
    this.lat,
    this.lng,
    this.deleted = false,
    this.ownedByCurrentUser = false,
    this.isNewLocal = false,
  });

  final String remoteId;
  final double? lat;
  final double? lng;
  final bool deleted;
  final bool ownedByCurrentUser;

  /// A linha local ainda não existia antes desta gravação.
  final bool isNewLocal;
}

/// O que o pull faz com o aviso. Sem mensagem, não notifica.
class SharedPinNoticePlan {
  const SharedPinNoticePlan({
    required this.idsToStore,
    this.message,
    this.payload,
  });

  final List<String> idsToStore;
  final String? message;
  final String? payload;
}

/// Primeira vez não anuncia: [idsToStore] são os ids desta rodada, já vistos.
/// Depois, só id de outra conta, não apagado, novo no aparelho e ainda não
/// anunciado. Vários pins viram uma frase só.
SharedPinNoticePlan resolveSharedPinNotice({
  required bool baselineReady,
  required Iterable<String> announcedIds,
  required List<SharedPinArrival> arrivals,
}) {
  final currentShared = <String>[];
  for (final arrival in arrivals) {
    final id = _eligibleSharedId(arrival);
    if (id == null || currentShared.contains(id)) continue;
    currentShared.add(id);
  }

  if (!baselineReady) {
    return SharedPinNoticePlan(idsToStore: currentShared);
  }

  final announced = announcedIds.map((id) => id.trim()).toSet();
  final fresh = <SharedPinArrival>[];
  final freshIds = <String>[];
  for (final arrival in arrivals) {
    final id = _eligibleSharedId(arrival);
    if (id == null || !arrival.isNewLocal) continue;
    if (announced.contains(id) || freshIds.contains(id)) continue;
    fresh.add(arrival);
    freshIds.add(id);
  }
  if (fresh.isEmpty) {
    return const SharedPinNoticePlan(idsToStore: []);
  }
  return SharedPinNoticePlan(
    idsToStore: freshIds,
    message: fresh.length == 1 ? sharedPinNoticeOne : sharedPinNoticeMany,
    payload: sharedPinMapPayload(fresh),
  );
}

/// Mantém os últimos [limit] ids. O mais recente fica no fim.
List<String> capSharedPinAnnouncedIds(List<String> ids, {int limit = 200}) {
  final unique = <String>[];
  for (final raw in ids) {
    final id = raw.trim();
    if (id.isEmpty) continue;
    unique.remove(id);
    unique.add(id);
  }
  if (unique.length <= limit) return List<String>.from(unique);
  return unique.sublist(unique.length - limit);
}

/// `/map?modo=foco&lat=&lng=` com 6 casas. Sem coordenada válida, nulo.
String? sharedPinMapPayload(List<SharedPinArrival> arrivals) {
  for (final arrival in arrivals) {
    final lat = arrival.lat;
    final lng = arrival.lng;
    if (!_focusCoordinate(lat, lng)) continue;
    return Uri(
      path: '/map',
      queryParameters: {
        'modo': 'foco',
        'lat': lat!.toStringAsFixed(6),
        'lng': lng!.toStringAsFixed(6),
      },
    ).toString();
  }
  return null;
}

/// Monta o plano de uma rodada de pull. A primeira rodada só grava ids.
SharedPinNoticePlan planSharedPinPull({
  required bool baselineReady,
  required List<String> announcedIds,
  required Iterable<Map<String, dynamic>> rows,
  required String currentUserId,
  required List<SharedPinArrival> fresh,
}) {
  final freshById = <String, SharedPinArrival>{
    for (final arrival in fresh) arrival.remoteId: arrival,
  };
  final ordered = rows.toList()
    ..sort((a, b) {
      final aAt = a['updated_at']?.toString() ?? '';
      final bAt = b['updated_at']?.toString() ?? '';
      return aAt.compareTo(bAt);
    });
  final arrivals = <SharedPinArrival>[];
  for (final remote in ordered) {
    final remoteId = (remote['id'] as String?)?.trim() ?? '';
    if (remoteId.isEmpty) continue;
    final owner = (remote['user_id'] as String?)?.trim() ?? '';
    final noted = freshById[remoteId];
    arrivals.add(
      SharedPinArrival(
        remoteId: remoteId,
        lat: noted?.lat,
        lng: noted?.lng,
        deleted: remote['deleted_at'] != null,
        ownedByCurrentUser: owner.isEmpty || owner == currentUserId,
        isNewLocal: noted != null,
      ),
    );
  }
  final plan = resolveSharedPinNotice(
    baselineReady: baselineReady,
    announcedIds: announcedIds,
    arrivals: arrivals,
  );
  if (!baselineReady) {
    return SharedPinNoticePlan(
      idsToStore: capSharedPinAnnouncedIds(plan.idsToStore),
    );
  }
  final message = plan.message;
  if (message == null) return const SharedPinNoticePlan(idsToStore: []);
  return SharedPinNoticePlan(
    idsToStore: capSharedPinAnnouncedIds([...announcedIds, ...plan.idsToStore]),
    message: message,
    payload: plan.payload,
  );
}

/// Ponto novo de outra conta, com a coordenada que o mapa consegue focar.
SharedPinArrival sharedPinArrivalFromRemote(Map<String, dynamic> remote) {
  final point = _pointFromRemote(remote);
  return SharedPinArrival(
    remoteId: (remote['id'] as String?)?.trim() ?? '',
    lat: point?.$1,
    lng: point?.$2,
    isNewLocal: true,
  );
}

(double, double)? _pointFromRemote(Map<String, dynamic> remote) {
  final direct = _pair(
    _number(remote, const ['latitude', 'lat']),
    _number(remote, const ['longitude', 'long']),
  );
  if (direct != null) return direct;
  final geometry = remote['geometry'];
  if (geometry == null) return null;
  try {
    final decoded = geometry is String ? jsonDecode(geometry) : geometry;
    if (decoded is! Map || decoded['type'] != 'Point') return null;
    final coordinates = decoded['coordinates'];
    if (coordinates is! List || coordinates.length < 2) return null;
    return _pair(_asDouble(coordinates[1]), _asDouble(coordinates[0]));
  } catch (_) {
    return null;
  }
}

(double, double)? _pair(double? lat, double? lng) {
  if (!_focusCoordinate(lat, lng)) return null;
  return (lat!, lng!);
}

double? _number(Map<String, dynamic> remote, List<String> keys) {
  for (final key in keys) {
    final value = remote[key];
    if (value == null) continue;
    final parsed = _asDouble(value);
    if (parsed != null) return parsed;
  }
  return null;
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

String? _eligibleSharedId(SharedPinArrival arrival) {
  if (arrival.ownedByCurrentUser || arrival.deleted) return null;
  final id = arrival.remoteId.trim();
  if (id.isEmpty) return null;
  return id;
}

/// Uma notificação por pull. Falha aqui não desfaz o que já foi gravado.
/// Pins que a Apple já mostrou entram na lista e não geram outro aviso.
Future<void> publishSharedPinNotice({
  required PreferencesService prefs,
  required NotificationService notifier,
  required List<SharedPinArrival> fresh,
  required Iterable<Map<String, dynamic>> rows,
  required String currentUserId,
  Future<List<String>> Function()? takeRemotePinIds,
}) async {
  try {
    final ready = prefs.getBool(sharedPinNoticeReadyKey) ?? false;
    final stored =
        prefs.getStringList(sharedPinAnnouncedIdsKey) ?? const <String>[];
    final remoteSeen = await takeRemotePinIds?.call() ?? const <String>[];
    final announced = capSharedPinAnnouncedIds([...stored, ...remoteSeen]);
    final plan = planSharedPinPull(
      baselineReady: ready,
      announcedIds: announced,
      rows: rows,
      currentUserId: currentUserId,
      fresh: fresh,
    );
    if (!ready) {
      await prefs.setStringList(
        sharedPinAnnouncedIdsKey,
        capSharedPinAnnouncedIds([...plan.idsToStore, ...remoteSeen]),
      );
      await prefs.setBool(sharedPinNoticeReadyKey, true);
      return;
    }
    final message = plan.message;
    if (message == null) {
      if (remoteSeen.isNotEmpty) {
        await prefs.setStringList(sharedPinAnnouncedIdsKey, announced);
      }
      return;
    }
    await notifier.showSharedPinNotification(
      title: 'SoloForte',
      body: message,
      payload: plan.payload,
    );
    await prefs.setStringList(sharedPinAnnouncedIdsKey, plan.idsToStore);
  } catch (error) {
    AppLogger.warning(
      'Aviso de ponto compartilhado não foi publicado',
      tag: 'OccurrenceSync',
      error: error,
    );
  }
}

bool _focusCoordinate(double? lat, double? lng) {
  if (lat == null || lng == null) return false;
  if (!lat.isFinite || !lng.isFinite) return false;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return false;
  if (lat == 0 && lng == 0) return false;
  return true;
}
