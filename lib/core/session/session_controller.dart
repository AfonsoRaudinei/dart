import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../infra/preferences_service.dart';
import '../../core/network/network_policy.dart';
import '../../core/state/map_state.dart';
import '../database/database_helper.dart';
import '../services/push_device_registrar.dart';
import '../services/sync_orchestrator.dart';
import 'local_session_identity.dart';
import 'pending_signup_role_store.dart';
import 'pending_apple_role_store.dart';
import 'session_auth_decision.dart';
import 'profile_role_resolver.dart';
import 'user_role.dart';
import 'session_models.dart';
import 'apple_sign_in.dart';
import 'apple_role_choice.dart';
import 'apple_role_choice_confirm.dart';
import 'apple_role_profile_cache.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';

part 'session_controller.g.dart';

typedef SessionLogoutInvalidation = void Function(Ref ref);

/// Deep link para o qual o Supabase redireciona após confirmação de e-mail.
/// Precisa estar na lista de Redirect URLs do projeto Supabase.
const String kAuthEmailRedirectUrl = 'soloforte://login';

const String _kMsgConexao =
    'Não foi possível conectar ao servidor. Verifique sua conexão e tente novamente.';

/// Traduz [AuthException] em mensagem pt-BR curta e sanitizada.
///
/// Nunca repassa `error.message` cru (pode conter e-mail, token ou detalhe
/// interno). Usa `code`/`statusCode` quando existirem e cai para o texto.
String traduzirAuthException(AuthException error) {
  if (error is AuthRetryableFetchException) return _kMsgConexao;

  if (error is AuthUnknownException) {
    return 'Não foi possível concluir a autenticação agora. Tente novamente em instantes.';
  }

  final code = (error.code ?? '').toLowerCase();
  final lower = error.message.toLowerCase();

  if (lower.contains('token has expired or is invalid')) {
    return 'Código inválido ou expirado. Peça um novo código.';
  }
  if (code == 'otp_expired' ||
      lower.contains('otp_expired') ||
      lower.contains('link is invalid') ||
      lower.contains('token has expired')) {
    return 'O link expirou ou já foi utilizado. Solicite um novo e-mail de confirmação.';
  }
  if (code == 'invalid_credentials' ||
      lower.contains('invalid login credentials') ||
      lower.contains('invalid email or password')) {
    return 'Email ou senha incorretos.';
  }
  if (code == 'user_already_exists' ||
      code == 'email_exists' ||
      lower.contains('user already registered') ||
      lower.contains('already been registered')) {
    return 'Este email já está cadastrado.';
  }
  if (code == 'email_not_confirmed' || lower.contains('email not confirmed')) {
    return 'Email não confirmado. Verifique sua caixa de entrada.';
  }
  if (lower.contains('password should be at least')) {
    return 'A senha deve ter pelo menos 8 caracteres.';
  }
  if (code == 'weak_password' ||
      lower.contains('weak password') ||
      lower.contains('easy to guess')) {
    return 'Senha muito fraca. Use pelo menos 8 caracteres, com letras e números.';
  }
  if (code == 'signup_disabled' ||
      code == 'email_provider_disabled' ||
      lower.contains('signup is disabled') ||
      lower.contains('signups not allowed') ||
      lower.contains('signup is not allowed')) {
    return 'O cadastro por e-mail está indisponível no momento. Tente novamente mais tarde.';
  }
  if (code == 'email_address_invalid' ||
      (lower.contains('email address') && lower.contains('invalid'))) {
    return 'Este endereço de e-mail não é válido. Verifique e tente novamente.';
  }
  if (code.contains('rate_limit') ||
      error.statusCode == '429' ||
      lower.contains('rate limit')) {
    return 'Muitas tentativas. Aguarde alguns minutos e tente novamente.';
  }
  if (lower.contains('error sending confirmation email') ||
      (lower.contains('error sending') && lower.contains('email'))) {
    return 'Não foi possível enviar o e-mail de confirmação agora. Tente novamente em alguns minutos.';
  }
  if (lower.contains('database error saving new user')) {
    return 'Não foi possível criar a conta agora. Tente novamente em instantes ou contate o suporte.';
  }
  if (lower.contains('network') ||
      lower.contains('socket') ||
      lower.contains('host lookup') ||
      lower.contains('connection')) {
    return _kMsgConexao;
  }
  return 'Erro de autenticação. Tente novamente.';
}

@Riverpod(keepAlive: true)
class SessionController extends _$SessionController {
  static final Map<String, SessionLogoutInvalidation> _logoutInvalidations =
      <String, SessionLogoutInvalidation>{};

  /// Registro global de invalidações a executar no logout.
  ///
  /// Deve ser chamado por providers keepAlive com dados específicos de usuário.
  static void registerLogoutInvalidation({
    required String key,
    required SessionLogoutInvalidation invalidate,
  }) {
    _logoutInvalidations[key] = invalidate;
  }

  StreamSubscription<AuthState>? _authSubscription;
  String? _lastHydrateUserId;
  bool _appleSignInInFlight = false;

  @override
  SessionState build() {
    try {
      LocalSessionIdentity.configure(ref.read(preferencesServiceProvider));
    } catch (_) {
      // Tests that do not initialize app bootstrap can still exercise session.
    }

    // Inicia listener do stream de autenticação do Supabase.
    // O stream emite imediatamente com o estado atual e depois em cada mudança.
    _startListening();

    // Garante cancelamento ao dispor o provider.
    ref.onDispose(() => _authSubscription?.cancel());

    // Estado síncrono inicial baseado na sessão persistida pelo Supabase.
    try {
      final currentUser = Supabase.instance.client.auth.currentUser;
      if (currentUser != null) {
        LocalSessionIdentity.remember(currentUser.id);
        _startAppleRoleChoicePersist(_armAppleRoleChoiceIfNeeded(currentUser));
        requestHydrateAfterAuth(currentUser.id);
        return SessionAuthenticated(currentUser);
      }
    } catch (_) {
      // Se Supabase não inicializou ou tem credenciais inválidas,
      // retorna estado de inicialização seguro.
    }
    // 🛡 gotrue 2.18.0: a sessão pode ser restaurada de forma assíncrona.
    // Retornar SessionUnknown em vez de SessionPublic garante que a janela
    // de bootstrap não seja confundida com "usuário deslogado" pelo router.
    // O onAuthStateChange atualizará para SessionAuthenticated ou SessionPublic
    // assim que a restauração do storage local for concluída.
    return const SessionUnknown();
  }

  void _startListening() {
    _authSubscription?.cancel();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (data) {
        final sessionUser = data.session?.user;
        final resolution = resolveAuthStreamEvent(
          event: data.event,
          sessionUser: sessionUser,
          previous: state,
        );

        // P3.2 — estado preciso para recovery
        if (data.event == AuthChangeEvent.passwordRecovery) {
          if (resolution.nextState != null) {
            state = resolution.nextState!;
          }
          return;
        }

        final user = sessionUser;
        if (user != null) {
          LocalSessionIdentity.remember(user.id);
          _startAppleRoleChoicePersist(_armAppleRoleChoiceIfNeeded(user));
          state = SessionAuthenticated(user);
          requestHydrateAfterAuth(user.id);
          unawaited(() async {
            try {
              await DatabaseHelper.instance.repairOrphanUserIds(user.id);
            } catch (e, st) {
              AppLogger.error(
                'repairOrphanUserIds falhou',
                tag: 'SessionController',
                error: e,
                stackTrace: st,
              );
            }
            try {
              await _ensureProfileComplete(loginEmail: user.email);
            } catch (_) {
              // Não bloquear autenticação por falha no bootstrap de perfil.
            }
          }());
          return;
        }

        // Sem user na sessão:
        // - signedOut → logout real: limpa identidade e vai a público
        // - initialSession null → confirma visitante (SessionPublic).
        //   NÃO usar SessionUnknown de novo: Riverpod não notifica
        //   SessionUnknown→SessionUnknown (const idêntico) → spinner/hold infinito.
        //   markSessionPublic() não apaga lastKnown persistido (só clear() remove).
        // - demais eventos sem sessão → sessão pública sem apagar lastKnown
        if (data.event == AuthChangeEvent.signedOut) {
          resetHydrateAfterAuth();
          LocalSessionIdentity.clear();
          _setAppleRoleChoicePendingUi(false);
          state = const SessionPublic();
          return;
        }

        if (data.event == AuthChangeEvent.initialSession) {
          // Se não há user na sessão inicial, confirma estado público.
          // SessionUnknown→SessionUnknown não notifica listeners (Riverpod equality),
          // causando spinner infinito no AppShell / hold branco em fresh install.
          if (resolution.nextState is SessionPublic) {
            LocalSessionIdentity.markSessionPublic();
            state = const SessionPublic();
          }
          return;
        }

        if (resolution.identity == SessionIdentityEffect.markPublic) {
          LocalSessionIdentity.markSessionPublic();
        }
        if (resolution.nextState != null) {
          state = resolution.nextState!;
        }
      },
      onError: (error) {
        // Refresh offline emite AuthRetryableFetchException e mantém currentUser.
        // Isso não é logout: derrubar para SessionPublic manda o app ao login.
        User? currentUser;
        try {
          currentUser = Supabase.instance.client.auth.currentUser;
        } catch (_) {}
        final resolution = resolveAuthStreamError(
          error: error,
          currentUser: currentUser,
          previous: state,
        );
        switch (resolution.identity) {
          case SessionIdentityEffect.remember:
            final id = currentUser?.id.trim() ?? '';
            if (id.isNotEmpty) LocalSessionIdentity.remember(id);
          case SessionIdentityEffect.markPublic:
            LocalSessionIdentity.markSessionPublic();
          case SessionIdentityEffect.clear:
            resetHydrateAfterAuth();
            LocalSessionIdentity.clear();
          case SessionIdentityEffect.none:
            break;
        }
        final next = resolution.nextState;
        if (next != null) state = next;
      },
    );
  }

  /// Login real via Supabase Auth.
  /// Lança exceção com mensagem tratável em caso de falha.
  /// Após login, garante que o perfil está completo (trigger cria vazio,
  /// esta chamada preenche nome/role do user_metadata).
  Future<void> login(String email, String password) async {
    try {
      AppConfig.validate();
      await NetworkPolicy.withTimeout(
        () => Supabase.instance.client.auth.signInWithPassword(
          email: email,
          password: password,
        ),
      );
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } on TimeoutException {
      throw Exception(
        'Não foi possível conectar ao servidor. Verifique sua conexão e tente novamente.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
    // O stream onAuthStateChange atualiza o state automaticamente.

    final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
    if (userId.isNotEmpty) {
      try {
        await DatabaseHelper.instance.repairOrphanUserIds(userId);
      } catch (e, st) {
        AppLogger.error(
          'repairOrphanUserIds falhou',
          tag: 'SessionController',
          error: e,
          stackTrace: st,
        );
      }
    }

    // Garantir que perfil criado pelo trigger está completo.
    // Se o cadastro foi feito com email confirmation, o perfil está vazio.
    // Esta chamada preenche os dados do user_metadata.
    try {
      await _ensureProfileComplete(loginEmail: email);
    } catch (_) {
      // Não bloquear login por falha no perfil
    }
  }

  Future<void> loginWithGoogle() async {
    try {
      AppConfig.validate();
      await NetworkPolicy.withTimeout(
        () => Supabase.instance.client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: '${AppConfig.supabaseUrl}/auth/v1/callback',
        ),
      );
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } on TimeoutException {
      throw Exception(
        'Não foi possível conectar ao servidor. Verifique sua conexão e tente novamente.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
  }

  Future<void> loginWithApple() async {
    _appleSignInInFlight = true;
    try {
      try {
        AppConfig.validate();
        await signInWithAppleNative();
      } on AppleSignInCanceled {
        rethrow;
      } on AuthException catch (e) {
        throw Exception(_traduzirAuthException(e));
      } on StateError {
        throw Exception(
          'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
        );
      } on TimeoutException {
        throw Exception(
          'Não foi possível conectar ao servidor. Verifique sua conexão e tente novamente.',
        );
      } on Exception {
        rethrow;
      } catch (e) {
        throw Exception(_traduzirErroDesconhecido(e));
      }

      final appleUser = Supabase.instance.client.auth.currentUser;
      if (appleUser != null) {
        final persist = _armAppleRoleChoiceIfNeeded(appleUser);
        if (persist != null) await persist;
      }

      final userId = appleUser?.id ?? '';
      if (userId.isNotEmpty) {
        try {
          await DatabaseHelper.instance.repairOrphanUserIds(userId);
        } catch (e, st) {
          AppLogger.error(
            'repairOrphanUserIds falhou',
            tag: 'SessionController',
            error: e,
            stackTrace: st,
          );
        }
      }

      try {
        await _ensureProfileComplete(loginEmail: appleUser?.email);
      } catch (_) {
        // Não bloquear login por falha no perfil
      }
    } finally {
      _appleSignInInFlight = false;
    }
  }

  /// Grava Produtor ou Consultor depois do primeiro login Apple.
  Future<void> confirmAppleRoleChoice(String role) async {
    // Recusa papel desconhecido antes de tocar no Supabase.
    if (role.toUserRole().isUnknown) {
      throw Exception('Escolha Produtor ou Consultor para continuar.');
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    await confirmAppleRoleChoiceSequence(
      role: role,
      userId: user?.id,
      displayName: (user?.userMetadata?['full_name'] as String?) ?? '',
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      updateProfileRole:
          ({
            required String userId,
            required String role,
            required String updatedAt,
          }) async {
            final updatedRows = await NetworkPolicy.withTimeout(
              () => client
                  .from('perfis')
                  .update({'role': role, 'updated_at': updatedAt})
                  .eq('id', userId)
                  .select('id'),
            );
            return updatedRows.length;
          },
      upsertProfile:
          ({
            required String userId,
            required String name,
            required String role,
            required String updatedAt,
          }) async {
            await NetworkPolicy.withTimeout(
              () => client.from('perfis').upsert({
                'id': userId,
                'name': name,
                'role': role,
                'updated_at': updatedAt,
              }),
            );
          },
      updateUserMetadataRole:
          ({required String role, required bool roleConfirmed}) async {
            await NetworkPolicy.withTimeout(
              () => client.auth.updateUser(
                UserAttributes(
                  data: {'role': role, 'role_confirmed': roleConfirmed},
                ),
              ),
            );
          },
      invalidateProfileCache: (userId) =>
          invalidateUserProfileCacheForAppleRoleChoice(userId: userId),
      clearPendingAppleRole: (userId) async {
        await _pendingAppleRoleStore()?.clear(userId);
      },
    );

    _setAppleRoleChoicePendingUi(false);

    final refreshed = client.auth.currentUser ?? user;
    if (refreshed != null) {
      state = SessionAuthenticated(refreshed);
    }
  }

  /// Preenche perfil vazio (criado pelo trigger) com dados do user_metadata.
  /// Idempotente: nunca sobrescreve dados válidos já existentes.
  /// Seguro para múltiplas execuções (login + bootstrap Map).
  Future<void> _ensureProfileComplete({String? loginEmail}) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final profile = await NetworkPolicy.withTimeout(
      () => client
          .from('perfis')
          .select('name, role')
          .eq('id', user.id)
          .maybeSingle(),
    );

    final metadataName = user.userMetadata?['full_name'] as String?;
    final metadataRole = user.userMetadata?['role'] as String?;
    final roleEmail = loginEmail ?? user.email;
    final pendingSignupRole = await _readPendingSignupRole(roleEmail);
    final appleRolePending = _isAppleRoleChoicePending(user);

    if (profile == null) {
      if (appleRolePending) {
        await NetworkPolicy.withTimeout(
          () => client.from('perfis').upsert({
            'id': user.id,
            'name': metadataName ?? '',
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        return;
      }
      final resolvedRole = ProfileRoleResolver.resolve(
        pendingSignupRole: pendingSignupRole,
        metadataRole: metadataRole,
        profileRole: null,
      );
      await NetworkPolicy.withTimeout(
        () => client.from('perfis').upsert({
          'id': user.id,
          'name': metadataName ?? '',
          'role': resolvedRole,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      if (metadataRole.toUserRole() != resolvedRole.toUserRole()) {
        await _syncAuthRole(client, resolvedRole);
      }
      await _pendingSignupRoleStore().clear(roleEmail);
      return;
    }

    final currentName = profile['name'] as String?;
    final currentRole = profile['role'] as String?;
    final resolvedRole = ProfileRoleResolver.resolve(
      pendingSignupRole: pendingSignupRole,
      metadataRole: metadataRole,
      profileRole: currentRole,
    );

    // Só atualizar campos que estão vazios — nunca sobrescrever dados válidos
    final updates = <String, dynamic>{};

    if (currentName == null || currentName.isEmpty) {
      updates['name'] = metadataName ?? '';
    }
    if (!appleRolePending &&
        ProfileRoleResolver.shouldUpdateProfileRole(
          pendingSignupRole: pendingSignupRole,
          metadataRole: metadataRole,
          profileRole: currentRole,
        )) {
      updates['role'] = resolvedRole;
    }

    if (updates.isEmpty) {
      if (!appleRolePending &&
          metadataRole.toUserRole() != resolvedRole.toUserRole()) {
        await _syncAuthRole(client, resolvedRole);
      }
      if (!appleRolePending) {
        await _pendingSignupRoleStore().clear(roleEmail);
      }
      return; // Perfil já completo — noop
    }

    await NetworkPolicy.withTimeout(
      () => client.from('perfis').update(updates).eq('id', user.id),
    );

    if (!appleRolePending &&
        metadataRole.toUserRole() != resolvedRole.toUserRole()) {
      await _syncAuthRole(client, resolvedRole);
    }
    if (!appleRolePending) {
      await _pendingSignupRoleStore().clear(roleEmail);
    }
  }

  Future<void> _syncAuthRole(SupabaseClient client, String role) async {
    try {
      await NetworkPolicy.withTimeout(
        () => client.auth.updateUser(UserAttributes(data: {'role': role})),
      );
    } catch (e, st) {
      AppLogger.error(
        'sync role falhou',
        tag: 'SessionController',
        error: e,
        stackTrace: st,
      );
    }
  }

  PendingSignupRoleStore _pendingSignupRoleStore() {
    return PendingSignupRoleStore(ref.read(preferencesServiceProvider));
  }

  PendingAppleRoleStore? _pendingAppleRoleStore() {
    try {
      return PendingAppleRoleStore(ref.read(preferencesServiceProvider));
    } catch (_) {
      return null;
    }
  }

  bool _isAppleRoleChoicePending(User user) {
    final store = _pendingAppleRoleStore();
    return isAppleRoleChoicePending(
      hasLocalPendingFlag: store?.isPending(user.id) ?? false,
      hasAppleIdentity: _appleSignInInFlight || userHasAppleIdentity(user),
      roleConfirmed: isAppleRoleConfirmed(user.userMetadata?['role_confirmed']),
    );
  }

  /// Memória + UI síncronos, antes de [SessionAuthenticated].
  /// Disco começa na hora; o Future completa quando gravou.
  Future<void>? _armAppleRoleChoiceIfNeeded(User user) {
    try {
      final store = _pendingAppleRoleStore();
      if (store == null) return null;
      if (!_isAppleRoleChoicePending(user)) {
        _setAppleRoleChoicePendingUi(false);
        return null;
      }
      final persist = store.markPending(user.id);
      _setAppleRoleChoicePendingUi(true);
      return persist;
    } catch (_) {
      // Sem prefs o login segue; o bootstrap ainda recusa gravar o papel.
      return null;
    }
  }

  void _startAppleRoleChoicePersist(Future<void>? persist) {
    if (persist == null) return;
    unawaited(
      persist.catchError((Object e, StackTrace st) {
        AppLogger.error(
          'persist pending apple role falhou',
          tag: 'SessionController',
          error: e,
          stackTrace: st,
        );
      }),
    );
  }

  void _setAppleRoleChoicePendingUi(bool pending) {
    try {
      ref.read(appleRoleChoicePendingProvider.notifier).setPending(pending);
    } catch (_) {}
  }

  Future<String?> _readPendingSignupRole(String? email) async {
    try {
      return await _pendingSignupRoleStore().readValidRole(email);
    } catch (_) {
      return null;
    }
  }

  /// Cadastro real via Supabase Auth.
  Future<void> signup(String name, String email, String password) async {
    try {
      AppConfig.validate();
      await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': name},
        emailRedirectTo: kAuthEmailRedirectUrl,
      );
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
    // O stream onAuthStateChange atualiza o state automaticamente.
  }

  /// Pede pull imediato após JWT. Uma vez por [userId]; rebuild não dispara de novo.
  /// Usado no `build()` (sessão persistida / iOS keychain) e no `onAuthStateChange`.
  @visibleForTesting
  void requestHydrateAfterAuth(String userId) {
    final normalized = userId.trim();
    if (normalized.isEmpty || normalized == _lastHydrateUserId) return;
    _lastHydrateUserId = normalized;
    try {
      unawaited(
        ref.read(syncOrchestratorProvider).triggerSync(SyncPriority.immediate),
      );
    } catch (e, st) {
      _lastHydrateUserId = null;
      AppLogger.error(
        'hydrate após auth falhou ao disparar sync',
        tag: 'SessionController',
        error: e,
        stackTrace: st,
      );
    }
    unawaited(registerPushDeviceIfPermitted());
  }

  @visibleForTesting
  void resetHydrateAfterAuth() {
    _lastHydrateUserId = null;
  }

  /// Logout real via Supabase Auth.
  ///
  /// 🛡 Preservação de dados: logout **não** chama [clearUserLocalData].
  /// SQLite do usuário permanece no aparelho para o próximo login.
  /// Wipe local só ocorre em [deleteAccount].
  Future<void> logout() async {
    resetHydrateAfterAuth();
    _invalidateUserScopedProviders();
    await forgetPushDevice();
    LocalSessionIdentity.clear();
    _setAppleRoleChoicePendingUi(false);

    await Supabase.instance.client.auth.signOut();
    // O stream onAuthStateChange seta state = SessionPublic() automaticamente.
  }

  /// Exclusão permanente da conta do usuário.
  ///
  /// Fluxo:
  /// 1. Chama Edge Function `delete-user` que remove dados em todas as tabelas
  /// 2. Limpa dados locais (SQLite, cache)
  /// 3. Invalida providers keepAlive
  /// 4. Faz signOut
  ///
  /// Apple Guidelines 5.1.1(v): obrigatório para apps com criação de conta.
  Future<void> deleteAccount() async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;

    if (userId == null || userId.isEmpty) {
      throw Exception('Nenhum usuário autenticado.');
    }

    // 1. Chamar Edge Function que deleta dados do servidor
    final response = await client.functions.invoke('delete-user');

    if (response.status != 200) {
      final errorMsg = response.data is Map
          ? (response.data as Map)['error'] ?? 'Erro desconhecido'
          : 'Erro ao excluir conta';
      throw Exception('Falha ao excluir conta: $errorMsg');
    }

    // 2. Limpar dados locais
    try {
      await _clearLocalUserData();
    } catch (e, st) {
      AppLogger.error(
        'clearLocalUserData falhou',
        tag: 'SessionController',
        error: e,
        stackTrace: st,
      );
    }

    // 3. Invalidar providers
    resetHydrateAfterAuth();
    _invalidateUserScopedProviders();
    await forgetPushDevice();
    LocalSessionIdentity.clear();
    try {
      await _pendingAppleRoleStore()?.clear(userId);
    } catch (_) {}
    _setAppleRoleChoicePendingUi(false);

    // 4. SignOut (sessão já invalidada no servidor)
    try {
      await client.auth.signOut();
    } catch (_) {
      // Conta já deletada — signOut pode falhar, ok
    }

    state = const SessionPublic();
  }

  void _invalidateUserScopedProviders() {
    // Invalidar via mecanismo de registro (providers que se auto-registraram)
    for (final entry in _logoutInvalidations.entries) {
      try {
        entry.value(ref);
      } catch (e, st) {
        AppLogger.error(
          'invalidate(${entry.key}) falhou',
          tag: 'SessionController',
          error: e,
          stackTrace: st,
        );
      }
    }

    // P1.A — invalidar providers keepAlive com dados de usuário
    final List<ProviderOrFamily> userScopedProviders = [
      activeLayerProvider,
      showMarkersProvider,
      showMarketingCasesProvider,
      publicationsDataProvider,
      publicacoesDataProvider,
    ];

    for (final provider in userScopedProviders) {
      try {
        ref.invalidate(provider);
      } catch (e, st) {
        AppLogger.error(
          'invalidate($provider) falhou',
          tag: 'SessionController',
          error: e,
          stackTrace: st,
        );
      }
    }
  }

  Future<void> _clearLocalUserData() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) return;
    await DatabaseHelper.instance.clearUserLocalData(userId);
  }

  String _traduzirAuthException(AuthException error) =>
      traduzirAuthException(error);

  String _traduzirErroDesconhecido(Object error) {
    final lower = error.toString().toLowerCase();
    if (lower.contains('supabase_url') ||
        lower.contains('supabase_anon_key') ||
        lower.contains('seu-projeto.supabase.co')) {
      return 'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.';
    }
    if (lower.contains('host lookup') ||
        lower.contains('socket') ||
        lower.contains('connection refused') ||
        lower.contains('network is unreachable')) {
      return 'Não foi possível conectar ao servidor. Verifique sua conexão e tente novamente.';
    }
    return 'Não foi possível completar a operação. Tente novamente.';
  }
}
