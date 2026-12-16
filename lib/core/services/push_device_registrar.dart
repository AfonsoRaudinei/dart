import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _channel = MethodChannel('soloforte/apns');

String? _lastRegisteredToken;

/// Grava o token APNs da conta logada. Não pede permissão.
/// Sem permissão, sem sessão ou fora do iOS, não faz nada.
Future<void> registerPushDeviceIfPermitted() async {
  if (!Platform.isIOS) return;
  final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
  if (userId.isEmpty) return;
  if (!await _notificationsAlreadyAllowed()) return;

  String? token;
  try {
    token = await _channel.invokeMethod<String>('token');
  } catch (_) {
    token = null;
  }
  final value = token?.trim() ?? '';
  if (value.isEmpty || value == _lastRegisteredToken) return;

  try {
    await Supabase.instance.client.from('user_push_devices').upsert({
      'user_id': userId,
      'platform': 'ios',
      'token': value,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
    _lastRegisteredToken = value;
  } catch (_) {}
}

/// Ids que a Apple já mostrou. O aviso local não repete esses pins.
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
