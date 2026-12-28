import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../session/local_session_identity.dart';

const _channel = MethodChannel('soloforte/apns');

String? _lastRegisteredUserId;
String? _lastRegisteredToken;

/// O mesmo token em outra conta precisa gravar de novo.
bool shouldUpsertPushToken({
  required String userId,
  required String token,
  required String? lastUserId,
  required String? lastToken,
}) {
  if (userId.isEmpty || token.isEmpty) return false;
  return userId != lastUserId || token != lastToken;
}

/// Grava o token APNs da conta logada. Não pede permissão.
/// Sem permissão, sem sessão ou fora do iOS, não faz nada.
Future<void> registerPushDeviceIfPermitted() async {
  if (!Platform.isIOS) return;
  final userId = LocalSessionIdentity.resolveUserId();
  if (userId.isEmpty) return;
  if (!await _notificationsAlreadyAllowed()) return;

  String? token;
  try {
    token = await _channel.invokeMethod<String>('token');
  } catch (_) {
    token = null;
  }
  final value = token?.trim() ?? '';
  if (!shouldUpsertPushToken(
    userId: userId,
    token: value,
    lastUserId: _lastRegisteredUserId,
    lastToken: _lastRegisteredToken,
  )) {
    return;
  }

  try {
    await Supabase.instance.client.from('user_push_devices').upsert({
      'user_id': userId,
      'platform': 'ios',
      'token': value,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    _lastRegisteredUserId = userId;
    _lastRegisteredToken = value;
  } catch (_) {}
}

/// Tira o aparelho da conta que está saindo. Sem isso o alerta continua nela.
Future<void> forgetPushDevice() async {
  final userId = LocalSessionIdentity.resolveUserId();
  final token = _lastRegisteredToken;
  _lastRegisteredUserId = null;
  _lastRegisteredToken = null;
  if (userId.isEmpty || token == null || token.isEmpty) return;
  try {
    await Supabase.instance.client
        .from('user_push_devices')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
  } catch (_) {}
}

/// Native avisa o Dart quando o banner de avaliação é tocado com o app já aberto.
void setReviewStoreTapHandler(void Function()? handler) {
  if (handler == null) {
    _channel.setMethodCallHandler(null);
    return;
  }
  _channel.setMethodCallHandler((call) async {
    if (call.method == 'reviewStoreTap') {
      handler();
    }
    return null;
  });
}

/// Ids que a Apple já mostrou. O aviso local não repete esses pins.
/// Toque no push de avaliação. Devolve true uma vez e limpa o pendente.
Future<bool> takeReviewStoreTap() async {
  if (!Platform.isIOS) return false;
  try {
    final raw = await _channel.invokeMethod<bool>('takeReviewStoreTap');
    return raw == true;
  } catch (_) {
    return false;
  }
}

Future<List<String>> takeRemoteSharedPinIds() async {
  if (!Platform.isIOS) return const [];
  try {
    final raw = await _channel.invokeMethod<List<dynamic>>('takeRemotePinIds');
    return (raw ?? const [])
        .map((item) => item.toString().trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
  } catch (_) {
    return const [];
  }
}

Future<bool> _notificationsAlreadyAllowed() async {
  if (Platform.isIOS) {
    final ios = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    final current = await ios?.checkPermissions();
    return current?.isEnabled == true;
  }
  final status = await Permission.notification.status;
  return status.isGranted || status.isLimited || status.isProvisional;
}
