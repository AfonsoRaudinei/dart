import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup_provider.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/presentation/screens/novo_case_sheet.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';

import 'fake_teste_execucao_lookup.dart';

void main() {
  testWidgets('plano pago começa sem metal e publica só ao tocar', (
    tester,
  ) async {
    final agora = DateTime.now();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clientLookupProvider.overrideWithValue(_FakeClientLookup()),
          fakeTesteExecucaoLookupOverride,
          planoAtivoProvider.overrideWith(
            (ref) async => UserPlan(
              id: 'paid',
              userId: 'u1',
              plano: PlanoTipo.ouro,
              origem: PlanoOrigem.pagamento,
              ativo: true,
              iniciouEm: agora,
              expiraEm: agora.add(const Duration(days: 90)),
              criadoEm: agora,
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: NovoCaseSheet(
              lat: -10,
              lng: -48,
              tipo: CaseTipo.resultado,
              onClose: _noop,
              onPublicar: _noopCase,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deixar no meu mapa'), findsOneWidget);
    expect(find.text('Publicar'), findsNothing);
    expect(find.text(PlanoMarketing.bronze.name.toUpperCase()), findsOneWidget);

    await tester.ensureVisible(find.text('BRONZE'));
    await tester.tap(find.text('BRONZE'));
    await tester.pumpAndSettle();
    expect(find.text('Publicar'), findsOneWidget);

    await tester.ensureVisible(find.text('BRONZE'));
    await tester.tap(find.text('BRONZE'));
    await tester.pumpAndSettle();
    expect(find.text('Deixar no meu mapa'), findsOneWidget);
  });
}

void _noop() {}

void _noopCase(MarketingCase _) {}

class _FakeClientLookup implements IClientLookup {
  @override
  Future<ClientSummary?> findById(String id) async => null;

  @override
  Future<List<ClientSummary>> listAtivos() async => const [];
}
