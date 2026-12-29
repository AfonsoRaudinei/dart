import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Contrato neutro: marca própria nos relatórios (ADR-012, Adendo 3).
///
/// `true` em plano pago ativo ou admin, `false` no gratuito ou vencido,
/// nulo enquanto o plano não foi lido. Registrado em `main.dart` pelo
/// adapter de `planos/`; `settings/` só lê.
final reportBrandingEntitlementProvider = Provider<bool?>((ref) => null);
