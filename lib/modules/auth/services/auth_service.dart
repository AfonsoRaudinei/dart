import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../core/config/app_config.dart';
import '../../../core/infra/preferences_service.dart';
import '../../../core/session/pending_signup_avatar_store.dart';
import '../../../core/session/pending_signup_role_store.dart';
import '../../../core/session/pending_apple_role_store.dart';
import '../../../core/session/apple_role_choice.dart';
import '../../../core/session/profile_role_resolver.dart';
import '../../../core/session/apple_sign_in.dart';
import '../../../core/session/session_controller.dart'
    show kAuthEmailRedirectUrl, traduzirAuthException;
import '../../../core/session/user_role.dart';
import '../../../core/network/network_policy.dart';
import '../models/register_dto.dart';
import 'package:soloforte_app/core/utils/app_logger.dart';

part 'auth_service.g.dart';

@riverpod
class AuthService extends _$AuthService {
  @override
  void build() {}

  SupabaseClient get _client => Supabase.instance.client;

  String get _oauthRedirectUrl => '${AppConfig.supabaseUrl}/auth/v1/callback';

  Future<AuthResponse> login(String email, String password) async {
    try {
      AppConfig.validate();
      final result = await NetworkPolicy.withTimeout(
        () => _client.auth.signInWithPassword(email: email, password: password),
      );
      await ensureProfileComplete();
      return result;
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
  }

  Future<void> loginWithGoogle() async {
    try {
      AppConfig.validate();
      await NetworkPolicy.withTimeout(
        () => _client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: _oauthRedirectUrl,
        ),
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
  }

  Future<void> loginWithApple() async {
    try {
      AppConfig.validate();
      await signInWithAppleNative();
      await _armAppleRoleChoiceIfNeeded(assumeAppleIdentity: true);
      await ensureProfileComplete();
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
  }

  Future<AuthResponse> register(RegisterDto dto) async {
    try {
      AppConfig.validate();
      final result = await NetworkPolicy.withTimeout(
        () => _client.auth.signUp(
          email: dto.email,
          password: dto.password,
          data: {'full_name': dto.name, 'role': dto.role, 'phone': dto.phone},
          emailRedirectTo: kAuthEmailRedirectUrl,
        ),
      );

      try {
        await _pendingSignupRoleStore().save(email: dto.email, role: dto.role);
      } catch (e) {
        AppLogger.error(
          'cache local do papel falhou',
          tag: 'AuthService',
          error: e,
        );
      }

      // Se sessão ativa (email-confirm desativado), completar perfil agora
      final userId = result.user?.id;
      if (result.session != null && userId != null) {
        try {
          await _completeProfile(userId: userId, dto: dto);
          await _pendingSignupRoleStore().clear(dto.email);
        } catch (e) {
          AppLogger.error(
            '_completeProfile falhou',
            tag: 'AuthService',
            error: e,
          );
          // Não bloquear cadastro por falha no perfil
        }
      } else if (dto.photo != null) {
        // Sem sessão (confirmação de e-mail pendente) não há como enviar a
        // foto ao Storage agora. Guarda localmente; o primeiro login
        // confirmado a envia via ensureProfileComplete().
        try {
          await _pendingSignupAvatarStore().save(
            email: dto.email,
            source: dto.photo!,
          );
        } catch (e) {
          AppLogger.error(
            'cache local da foto falhou',
            tag: 'AuthService',
            error: e,
          );
        }
      }

      return result;
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
  }

  /// Reenvia o e-mail de confirmação de cadastro (link expirado/consumido).
  Future<void> resendSignupConfirmation(String email) async {
    try {
      AppConfig.validate();
      await NetworkPolicy.withTimeout(
        () => _client.auth.resend(
          type: OtpType.signup,
          email: email.trim(),
          emailRedirectTo: kAuthEmailRedirectUrl,
        ),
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
  }

  /// Confirma o cadastro com o código de 6 dígitos enviado por e-mail.
  ///
  /// Alternativa ao link (scanners de e-mail, outro aparelho). Em caso de
  /// sucesso a sessão fica ativa e o router redireciona.
  Future<AuthResponse> verifySignupCode({
    required String email,
    required String code,
  }) async {
    try {
      AppConfig.validate();
      final normalizedEmail = email.trim();
      final result = await NetworkPolicy.withTimeout(
        () => _client.auth.verifyOTP(
          type: OtpType.signup,
          email: normalizedEmail,
          token: code.trim(),
        ),
      );

      if (result.session != null) {
        try {
          await ensureProfileComplete();
          await _pendingSignupRoleStore().clear(normalizedEmail);
        } catch (e) {
          AppLogger.error(
            'perfil pós-confirmação falhou',
            tag: 'AuthService',
            error: e,
          );
          // Não bloquear a confirmação por falha no perfil
        }
      }

      return result;
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
  }

  Future<void> recoverPassword(String email) async {
    try {
      AppConfig.validate();
      await NetworkPolicy.withTimeout(
        () => _client.auth.resetPasswordForEmail(
          email,
          redirectTo: 'soloforte://reset-password',
        ),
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
  }

  Future<UserResponse> updatePassword(String newPassword) async {
    try {
      AppConfig.validate();
      final result = await NetworkPolicy.withTimeout(
        () => _client.auth.updateUser(UserAttributes(password: newPassword)),
      );
      return result;
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
  }

  Future<void> logout() async {
    try {
      AppConfig.validate();
      await NetworkPolicy.withTimeout(() => _client.auth.signOut());
    } on AuthException catch (e) {
      throw Exception(_traduzirAuthException(e));
    } on StateError {
      throw Exception(
        'Configuração inválida do aplicativo. Reinstale a versão mais recente ou contate o suporte.',
      );
    } catch (e) {
      throw Exception(_traduzirErroDesconhecido(e));
    }
  }

  /// Garante que o perfil do usuário logado está completo.
  ///
  /// Idempotente: nunca sobrescreve dados válidos já existentes.
  /// Seguro para múltiplas execuções (login + bootstrap Map).
  ///
  /// Perfil mínimo funcional: `id` + `role` (obrigatórios).
  /// `name` é visual — não bloqueia funcionalidade se ausente.
  Future<void> ensureProfileComplete() async {
    await _ensureProfileFields();
    await _applyPendingAvatar();
  }

  /// Envia a foto escolhida no cadastro (guardada localmente enquanto o
  /// e-mail não estava confirmado) e grava `perfis.photo_url`.
  ///
  /// Nunca sobrescreve foto já existente. Se o upload falhar, mantém o
  /// arquivo local para nova tentativa no próximo login. Não lança.
  Future<void> _applyPendingAvatar() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) return;

      final store = _pendingSignupAvatarStore();
      final file = await store.readValid(user.email);
      if (file == null) return;

      final profile = await NetworkPolicy.withTimeout(
        () => _client
            .from('perfis')
            .select('photo_url')
            .eq('id', user.id)
            .maybeSingle(),
      );
      final currentPhoto = (profile?['photo_url'] as String?)?.trim();
      if (currentPhoto != null && currentPhoto.isNotEmpty) {
        await store.clear(user.email);
        return;
      }

      final photoUrl = await _uploadAvatar(userId: user.id, file: file);
      if (photoUrl == null) return; // tenta de novo no próximo login

      await NetworkPolicy.withTimeout(
        () => _client
            .from('perfis')
            .update({'photo_url': photoUrl})
            .eq('id', user.id),
      );
      await store.clear(user.email);
    } catch (e) {
      AppLogger.error(
        'Erro ao aplicar foto pendente',
        tag: 'AuthService',
        error: e,
      );
    }
  }

  Future<void> _ensureProfileFields() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) return;

      // Buscar perfil atual
      final profile = await NetworkPolicy.withTimeout(
        () => _client
            .from('perfis')
            .select('name, role, phone')
            .eq('id', user.id)
            .maybeSingle(),
      );

      final currentName = profile?['name'] as String?;
      final currentRole = profile?['role'] as String?;
      final currentPhone = profile?['phone'] as String?;
      final metadataName = user.userMetadata?['full_name'] as String?;
      final metadataPhone = (user.userMetadata?['phone'] as String?)?.trim();
      final metadataRole = user.userMetadata?['role'] as String?;
      final pendingSignupRole = await _readPendingSignupRole(user.email);
      final appleRolePending = _isAppleRoleChoicePending(user);
      final resolvedRole = ProfileRoleResolver.resolve(
        pendingSignupRole: pendingSignupRole,
        metadataRole: metadataRole,
        profileRole: currentRole,
      );

      if (profile == null) {
        // Perfil não existe (edge case — trigger falhou?) — criar via upsert
        AppLogger.debug(
          'Perfil não encontrado. Criando...',
          tag: 'AuthService',
        );
        if (appleRolePending) {
          await NetworkPolicy.withTimeout(
            () => _client.from('perfis').upsert({
              'id': user.id,
              'name': metadataName ?? '',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            }),
          );
          return;
        }
        await NetworkPolicy.withTimeout(
          () => _client.from('perfis').upsert({
            'id': user.id,
            'name': metadataName ?? '',
            'role': resolvedRole,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
        );
        if (metadataRole.toUserRole() != resolvedRole.toUserRole()) {
          await _syncAuthRole(resolvedRole);
        }
        await _pendingSignupRoleStore().clear(user.email);
        return;
      }

      // Só atualizar campos vazios — nunca sobrescrever dados válidos
      final updates = <String, dynamic>{};

      if (currentName == null || currentName.isEmpty) {
        updates['name'] = metadataName ?? '';
      }
      if ((currentPhone == null || currentPhone.trim().isEmpty) &&
          metadataPhone != null &&
          metadataPhone.isNotEmpty) {
        updates['phone'] = metadataPhone;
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
          await _syncAuthRole(resolvedRole);
        }
        if (!appleRolePending) {
          await _pendingSignupRoleStore().clear(user.email);
        }
        return; // Perfil já completo — noop
      }

      await NetworkPolicy.withTimeout(
        () => _client.from('perfis').update(updates).eq('id', user.id),
      );
      if (!appleRolePending &&
          metadataRole.toUserRole() != resolvedRole.toUserRole()) {
        await _syncAuthRole(resolvedRole);
      }
      if (!appleRolePending) {
        await _pendingSignupRoleStore().clear(user.email);
      }
      AppLogger.debug('Perfil completado: ${updates.keys}', tag: 'AuthService');
    } on PostgrestException catch (e) {
      // Não bloquear login por falha no perfil
      AppLogger.error('Erro ao completar perfil', tag: 'AuthService', error: e);
    } catch (e) {
      AppLogger.error(
        'Erro inesperado no perfil',
        tag: 'AuthService',
        error: e,
      );
    }
  }

  /// Preenche perfil com dados completos (nome, telefone, role, avatar).
  /// Chamado quando sessão está disponível (email confirmation desativada
  /// ou após login confirmado).
  Future<void> _completeProfile({
    required String userId,
    required RegisterDto dto,
  }) async {
    final photoUrl = dto.photo == null
        ? null
        : await _uploadAvatar(userId: userId, file: dto.photo!);

    // UPDATE (não INSERT) — perfil já criado pelo trigger
    try {
      await NetworkPolicy.withTimeout(
        () => _client
            .from('perfis')
            .update({
              'name': dto.name,
              'phone': dto.phone,
              'role': dto.role,
              'photo_url': photoUrl,
            })
            .eq('id', userId),
      );
      await _syncAuthRole(dto.role);
    } on PostgrestException catch (e) {
      AppLogger.error('Erro ao atualizar perfil', tag: 'AuthService', error: e);
      // Não bloquear cadastro por falha no update de perfil
    }
  }

  /// Envia [file] ao bucket `avatars` em `<userId>/<timestamp>.<ext>` e
  /// devolve a URL pública, ou `null` se o upload falhar.
  Future<String?> _uploadAvatar({
    required String userId,
    required File file,
  }) async {
    final fileExt = file.path.split('.').last;
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$fileExt';
    final filePath = '$userId/$fileName';

    try {
      await NetworkPolicy.withTimeout(
        () => _client.storage
            .from('avatars')
            .upload(
              filePath,
              file,
              fileOptions: const FileOptions(
                cacheControl: '3600',
                upsert: true,
              ),
            ),
      );
      return _client.storage.from('avatars').getPublicUrl(filePath);
    } catch (e) {
      AppLogger.error('Erro no upload de avatar', tag: 'AuthService', error: e);
      return null;
    }
  }

  Future<void> _syncAuthRole(String role) async {
    final normalizedRole = role.toUserRole().isUnknown
        ? UserRole.produtor.value
        : role.toUserRole().value;
    try {
      await NetworkPolicy.withTimeout(
        () => _client.auth.updateUser(
          UserAttributes(data: {'role': normalizedRole}),
        ),
      );
    } catch (e) {
      AppLogger.error(
        'Falha ao sincronizar role na sessão',
        tag: 'AuthService',
        error: e,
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

  bool _isAppleRoleChoicePending(
    User user, {
    bool assumeAppleIdentity = false,
  }) {
    final store = _pendingAppleRoleStore();
    return isAppleRoleChoicePending(
      hasLocalPendingFlag: store?.isPending(user.id) ?? false,
      hasAppleIdentity: assumeAppleIdentity || userHasAppleIdentity(user),
      metadataRole: user.userMetadata?['role'] as String?,
      createdAt: DateTime.tryParse(user.createdAt),
    );
  }

  Future<void> _armAppleRoleChoiceIfNeeded({
    bool assumeAppleIdentity = false,
  }) async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) return;
      final store = _pendingAppleRoleStore();
      if (store == null) return;
      if (!_isAppleRoleChoicePending(
        user,
        assumeAppleIdentity: assumeAppleIdentity,
      )) {
        return;
      }
      final persist = store.markPending(user.id);
      ref.read(appleRoleChoicePendingProvider.notifier).setPending(true);
      await persist;
    } catch (_) {}
  }

  PendingSignupAvatarStore _pendingSignupAvatarStore() {
    return PendingSignupAvatarStore(ref.read(preferencesServiceProvider));
  }

  Future<String?> _readPendingSignupRole(String? email) async {
    try {
      return await _pendingSignupRoleStore().readValidRole(email);
    } catch (_) {
      return null;
    }
  }

  // --- auxiliar ---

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
