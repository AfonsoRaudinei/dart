import '../infra/preferences_service.dart';

/// Flag local, por user id, de que a conta Apple ainda precisa escolher
/// Produtor ou Consultor. Sem TTL: se o app fechar, a escolha continua.
class PendingAppleRoleStore {
  PendingAppleRoleStore(this._preferences);

  static const _keyPrefix = 'auth.pending_apple_role.';

  /// Memória síncrona: o listener de auth não pode esperar o disco
  /// antes de [SessionAuthenticated] e do redirect.
  static final Set<String> _memory = <String>{};

  final PreferencesService _preferences;

  /// Marca pendente em memória na hora e devolve o Future da gravação em disco.
  ///
  /// O listener de auth chama isto sem await: a memória já vale para o
  /// redirect. Quem puder esperar (login Apple) deve awaitar o Future.
  Future<void> markPending(String userId) {
    final id = userId.trim();
    if (id.isEmpty) return Future<void>.value();
    _memory.add(id);
    return _persist(id);
  }

  Future<void> _persist(String id) async {
    final written = await _preferences.setString(_keyFor(id), '1');
    if (!written) {
      throw StateError('pending apple role persist failed');
    }
  }

  bool isPending(String? userId) {
    final id = (userId ?? '').trim();
    if (id.isEmpty) return false;
    if (_memory.contains(id)) return true;
    final raw = _preferences.getString(_keyFor(id));
    return raw != null && raw.isNotEmpty;
  }

  Future<void> clear(String? userId) async {
    final id = (userId ?? '').trim();
    if (id.isEmpty) return;
    _memory.remove(id);
    await _preferences.remove(_keyFor(id));
  }

  /// Só para testes: zera a memória entre casos.
  static void resetMemoryForTest() => _memory.clear();

  static String _keyFor(String userId) => '$_keyPrefix$userId';
}
