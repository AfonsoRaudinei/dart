import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/carteira/domain/carteira_potencial.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_meta.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/categoria_global.dart';
import 'package:soloforte_app/modules/carteira/presentation/providers/carteira_providers.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/categoria_meta_card.dart';

void main() {
  setUp(() {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember('u');
  });

  testWidgets('mostra meta, vendido, falta, potencial e o aviso', (
    tester,
  ) async {
    final t = DateTime(2026);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          carteiraClientesProvider.overrideWith(
            (ref) async => [
              const ClientSummary(
                id: 'a',
                name: 'A',
                areaTotal: 10000,
                active: true,
              ),
            ],
          ),
          resumoRealizadoProvider((
            clienteId: null,
            categoriaId: 'c',
          )).overrideWith(
            (ref) async => const ResumoRealizado(vendido: 5400, perdido: 8100),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CategoriaMetaCard(
                categoria: CategoriaGlobal(
                  id: 'c',
                  userId: 'u',
                  nome: 'T.A',
                  cor: '#4ADE80',
                  ativo: true,
                  ordem: 0,
                  valorReferencia: 18,
                  createdAt: t,
                  updatedAt: t,
                ),
                meta: CarteiraMeta(
                  id: 'm',
                  userId: 'u',
                  safraId: 's',
                  categoriaId: 'c',
                  quantidade: 200000,
                  createdAt: t,
                  updatedAt: t,
                ),
                valorGrao: 110,
                podeEditarMeta: true,
                onEditCategoria: () {},
                onDesativarCategoria: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Minha meta nesta safra'), findsOneWidget);
    expect(find.text(r'R$ 200.000'), findsOneWidget);
    expect(find.text(r'Vendido R$ 5.400 (2,7%)'), findsOneWidget);
    expect(find.text(r'Falta R$ 194.600'), findsOneWidget);
    expect(find.text(r'Potencial dos produtores: R$ 180.000'), findsOneWidget);
    expect(find.textContaining('maior que o potencial'), findsOneWidget);
  });
}
