import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../domain/marketing_case_audience.dart';

typedef MarketingCaseViewsRpc =
    Future<Object?> Function(String function, Map<String, dynamic> params);

/// Visualizações dos cases (ADR-086). Só online: sem SQLite e sem fila.
class MarketingCaseViewsRepository {
  MarketingCaseViewsRepository({MarketingCaseViewsRpc? rpc})
    : _rpc = rpc ?? _supabaseRpc;

  static const deviceIdKey = 'marketing_case_views_device_id_v1';

  final MarketingCaseViewsRpc _rpc;
  Future<String>? _deviceId;

  // O cliente é resolvido só na chamada: sem Supabase inicializado, a falha
  // chega a quem chamou como erro do Future.
  static Future<Object?> _supabaseRpc(
    String function,
    Map<String, dynamic> params,
  ) async {
    return await Supabase.instance.client.rpc<Object?>(
      function,
      params: params,
    );
  }

  Future<void> register(String caseId) async {
    await _rpc('register_marketing_case_view', {
      'p_case_id': caseId,
      'p_device_id': await deviceId(),
    });
  }

  Future<MarketingCaseAudience?> fetchAudience(String caseId) async {
    final response = await _rpc('get_marketing_case_audience', {
      'p_case_id': caseId,
    });
    return MarketingCaseAudience.fromJson(response);
  }

  /// UUID aleatório do aparelho, usado para contar quem abre sem login.
  Future<String> deviceId() {
    return _deviceId ??= _loadDeviceId().onError<Object>((error, stack) {
      _deviceId = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  static Future<String> _loadDeviceId() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(deviceIdKey);
    if (stored != null && Uuid.isValidUUID(fromString: stored)) return stored;
    final created = const Uuid().v4();
    await preferences.setString(deviceIdKey, created);
    return created;
  }
}
