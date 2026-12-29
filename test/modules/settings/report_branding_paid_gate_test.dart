import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:soloforte_app/core/router/app_routes.dart';
import 'package:soloforte_app/modules/settings/presentation/widgets/report_branding_paid_gate.dart';

/// ADR-012, Adendo 3: Meu Logo no plano gratuito.
void main() {
  Widget host(Widget child, {List<String>? visited}) {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(body: child),
        ),
        GoRoute(
          path: AppRoutes.meuPlano,
          builder: (_, _) {
            visited?.add(AppRoutes.meuPlano);
            return const Scaffold(body: Text('Meu Plano'));
          },
        ),
      ],
    );
    return MaterialApp.router(routerConfig: router);
  }

  testWidgets('gratuito: aviso do plano pago e botão para os planos', (
    tester,
  ) async {
    final visited = <String>[];
    await tester.pumpWidget(
      host(
        const ReportBrandingPaidGate(checking: false, hasSavedBranding: false),
        visited: visited,
      ),
    );

    expect(find.byKey(const Key('report-branding-paid-gate')), findsOneWidget);
    expect(find.textContaining('planos pagos'), findsOneWidget);
    expect(find.textContaining('continua guardada'), findsNothing);

    await tester.tap(find.text('Ver planos'));
    await tester.pumpAndSettle();
    expect(visited, [AppRoutes.meuPlano]);
  });

  testWidgets('plano vencido com marca salva avisa que ela volta', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const ReportBrandingPaidGate(checking: false, hasSavedBranding: true),
      ),
    );

    expect(find.textContaining('continua guardada'), findsOneWidget);
  });

  testWidgets('plano ainda não lido: espera, sem aviso de bloqueio', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const ReportBrandingPaidGate(checking: true, hasSavedBranding: false),
      ),
    );

    expect(
      find.byKey(const Key('report-branding-checking-plan')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('report-branding-paid-gate')), findsNothing);
  });
}
