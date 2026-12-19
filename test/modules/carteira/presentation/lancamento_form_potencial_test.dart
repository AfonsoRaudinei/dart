import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/session/local_session_identity.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_lancamento.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_safra.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/categoria_global.dart';
import 'package:soloforte_app/modules/carteira/domain/repositories/i_carteira_repository.dart';
import 'package:soloforte_app/modules/carteira/presentation/providers/carteira_providers.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/lancamento_form_dialog.dart';

class _Repo extends Fake implements ICarteiraRepository {
  CarteiraLancamento? salvo;

  @override
  Future<CarteiraSafra> ensureSafraAtiva(String userId) async => CarteiraSafra(
    id: 's',
    userId: userId,
    nome: 'S',
    dataInicio: DateTime(2026),
    dataFim: DateTime(2027),
    ativa: true,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  @override
  Future<void> saveLancamento(CarteiraLancamento l) async => salvo = l;
}

void main() {
  setUp(() {
    LocalSessionIdentity.resetForTesting();
    LocalSessionIdentity.remember('u');
  });

  testWidgets('registra sem meta, com quantidade = potencial × %', (
    tester,
  ) async {
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          carteiraRepositoryProvider.overrideWithValue(repo),
          safraAtivaProvider.overrideWith((ref) async => null),
          lancamentosSafraProvider((
            categoriaId: 'c',
            clienteId: 'a',
          )).overrideWith((ref) async => []),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LancamentoFormDialog(
              categoria: CategoriaGlobal(
                id: 'c',
                userId: 'u',
                nome: 'T.A',
                cor: '#4ADE80',
                ativo: true,
                ordem: 0,
                valorReferencia: 18,
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
              clienteId: 'a',
              clienteNome: 'A',
              clientAreaHa: 750,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(r'Potencial deste produtor: R$ 13.500'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '40');
    await tester.pumpAndSettle();
    expect(find.textContaining(r'R$ 5.400'), findsOneWidget);

    await tester.ensureVisible(find.text('Vendido'));
    await tester.tap(find.text('Vendido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    expect(repo.salvo?.quantidade, 5400);
    expect(repo.salvo?.closedPercent, 40);
  });

  testWidgets('sem valor por hectare não registra', (tester) async {
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          carteiraRepositoryProvider.overrideWithValue(repo),
          safraAtivaProvider.overrideWith((ref) async => null),
          lancamentosSafraProvider((
            categoriaId: 'c',
            clienteId: 'a',
          )).overrideWith((ref) async => []),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: LancamentoFormDialog(
              categoria: CategoriaGlobal(
                id: 'c',
                userId: 'u',
                nome: 'T.A',
                cor: '#4ADE80',
                ativo: true,
                ordem: 0,
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
              ),
              clienteId: 'a',
              clienteNome: 'A',
              clientAreaHa: 750,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Informar valor por hectare'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '40');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Vendido'));
    await tester.tap(find.text('Vendido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();

    expect(repo.salvo, isNull);
    expect(find.textContaining('para registrar'), findsOneWidget);
  });
}
