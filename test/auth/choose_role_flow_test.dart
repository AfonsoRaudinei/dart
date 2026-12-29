import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/modules/auth/pages/choose_role_page.dart';
import 'package:soloforte_app/modules/auth/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeAuthService extends AuthService {
  String? lastConfirmedRole;
  bool shouldThrow = false;

  @override
  Future<void> confirmUserRole(String role) async {
    if (shouldThrow) {
      throw Exception('Falha ao salvar');
    }
    lastConfirmedRole = role;
  }

  @override
  void build() {}
}

void main() {
  late FakeAuthService fakeAuthService;

  setUp(() {
    fakeAuthService = FakeAuthService();
  });

  Widget createWidget() {
    return ProviderScope(
      overrides: [authServiceProvider.overrideWith(() => fakeAuthService)],
      child: MaterialApp(
        home: const ChooseRolePage(),
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.map) {
            return MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Map Page')),
            );
          }
          return null;
        },
      ),
    );
  }

  testWidgets('Continuar enabled and Consultor calls confirmUserRole', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(createWidget());
    await tester.pumpAndSettle();

    final button = find.byKey(const Key('choose_role_submit'));
    expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);

    await tester.tap(find.text('Consultor'));
    await tester.pumpAndSettle();

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(fakeAuthService.lastConfirmedRole, 'consultor');
  });
}