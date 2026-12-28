import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../network/network_policy.dart';

/// Cancelamento da folha nativa da Apple. A UI ignora, sem snackbar.
class AppleSignInCanceled implements Exception {
  const AppleSignInCanceled();
}

/// SHA-256 hex do nonce cru. A Apple recebe o hash; o Supabase recebe o cru.
String hashedAppleNonce(String rawNonce) {
  return sha256.convert(utf8.encode(rawNonce)).toString();
}

/// Sign in with Apple nativo fica só no iPhone/iPad.
bool get appleSignInSupportedOnThisPlatform =>
    defaultTargetPlatform == TargetPlatform.iOS;

/// Login nativo com Apple ID e sessão no Supabase via ID token.
///
/// A folha da Apple não entra no timeout de rede: o usuário pode demorar
/// para confirmar Face ID. Só a troca do token e o update do nome usam
/// [NetworkPolicy.withTimeout].
Future<AuthResponse> signInWithAppleNative() async {
  if (!appleSignInSupportedOnThisPlatform) {
    throw Exception('Entre com a Apple no iPhone.');
  }

  final supabase = Supabase.instance.client;
  final rawNonce = supabase.auth.generateRawNonce();
  final hashedNonce = hashedAppleNonce(rawNonce);

  late final AuthorizationCredentialAppleID credential;
  try {
    credential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: hashedNonce,
    );
  } on SignInWithAppleAuthorizationException catch (e) {
    if (e.code == AuthorizationErrorCode.canceled) {
      throw const AppleSignInCanceled();
    }
    throw Exception('Não foi possível entrar com a Apple. Tente de novo.');
  } on SignInWithAppleNotSupportedException {
    throw Exception('Não foi possível entrar com a Apple. Tente de novo.');
  }

  final idToken = credential.identityToken;
  if (idToken == null || idToken.isEmpty) {
    throw Exception('Não foi possível entrar com a Apple. Tente de novo.');
  }

  final authResponse = await NetworkPolicy.withTimeout(
    () => supabase.auth.signInWithIdToken(
      provider: OAuthProvider.apple,
      idToken: idToken,
      nonce: rawNonce,
    ),
  );

  final givenName = credential.givenName?.trim();
  final familyName = credential.familyName?.trim();
  final hasGiven = givenName != null && givenName.isNotEmpty;
  final hasFamily = familyName != null && familyName.isNotEmpty;
  if (hasGiven || hasFamily) {
    final fullName = [
      if (hasGiven) givenName,
      if (hasFamily) familyName,
    ].join(' ');
    try {
      await NetworkPolicy.withTimeout(
        () => supabase.auth.updateUser(
          UserAttributes(
            data: {
              'full_name': fullName,
              if (hasGiven) 'given_name': givenName,
              if (hasFamily) 'family_name': familyName,
            },
          ),
        ),
      );
    } catch (_) {
      // A sessão já está ativa. O perfil segue com o que o trigger gravou.
    }
  }

  return authResponse;
}
