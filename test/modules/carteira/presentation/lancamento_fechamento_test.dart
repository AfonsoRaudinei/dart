import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/carteira/domain/entities/carteira_lancamento.dart';
import 'package:soloforte_app/modules/carteira/presentation/widgets/tipo_fechamento_toggle.dart';

void main() {
  group('CarteiraLancamento.validarRegrasFechamento', () {
    test('exige tipo de fechamento', () {
      expect(
        CarteiraLancamento.validarRegrasFechamento(
          closedPercent: 50,
          tipoFechamento: null,
        ),
        isNotNull,
      );
    });

    test('permite vendido com venda parcial ou zero', () {
      expect(
        CarteiraLancamento.validarRegrasFechamento(
          closedPercent: 25,
          tipoFechamento: TipoFechamento.vendido,
        ),
        isNull,
      );
      expect(
        CarteiraLancamento.validarRegrasFechamento(
          closedPercent: 0,
          tipoFechamento: TipoFechamento.vendido,
        ),
        isNull,
      );
    });

    test('perdido exige percentual maior que 0 e concorrente', () {
      String? validar(double pct, [String? nome]) =>
          CarteiraLancamento.validarRegrasFechamento(
            closedPercent: pct,
            tipoFechamento: TipoFechamento.perdido,
            nomeConcorrente: nome,
          );
      expect(validar(60, 'Concorrente A'), isNull);
      expect(validar(0, 'Concorrente A'), isNotNull);
      expect(validar(60), isNotNull);
    });
  });

  group('perdido 60% + vendido 40%', () {
    CarteiraLancamento item(String id, double pct, TipoFechamento tipo) =>
        CarteiraLancamento(
          id: id,
          userId: 'u1',
          safraId: 's1',
          categoriaId: 'c1',
          clienteId: 'cl1',
          quantidade: pct,
          closedPercent: pct,
          tipoFechamento: tipo,
          dataLancamento: DateTime(2026, 3, 21),
          createdAt: DateTime(2026, 3, 21),
        );

    test('sobra 40% após perder 60% e 0% após vender o resto', () {
      final perdido = item('p', 60, TipoFechamento.perdido);
      final vendido = item('v', 40, TipoFechamento.vendido);

      expect(CarteiraLancamento.percentualDisponivel([perdido]), 40);
      expect(CarteiraLancamento.percentualDisponivel([perdido, vendido]), 0);
      expect(
        CarteiraLancamento.percentualDisponivel([
          perdido,
          vendido,
        ], ignorarId: 'v'),
        40,
      );
      expect(
        CarteiraLancamento.somarPercentualVendido([perdido, vendido]),
        40,
      );
      expect(
        CarteiraLancamento.somarPercentualPerdido([perdido, vendido]),
        60,
      );
    });

    test('perdido não soma volume realizado', () {
      final salvo = CarteiraLancamento.sanitizarCamposConcorrente(
        item('p', 60, TipoFechamento.perdido),
      );
      expect(salvo.quantidade, 0);
      expect(salvo.closedPercent, 60);
    });
  });

  group('CarteiraLancamento.sanitizarCamposConcorrente', () {
    test('remove dados de concorrente quando tipo não é perdido', () {
      final original = CarteiraLancamento(
        id: 'l1',
        userId: 'u1',
        safraId: 's1',
        categoriaId: 'c1',
        clienteId: 'cl1',
        quantidade: 0,
        tipoFechamento: TipoFechamento.vendido,
        nomeConcorrente: 'Concorrente X',
        motivoFechamento: 'Legado',
        dataFechamento: DateTime(2026, 3, 20),
        dataLancamento: DateTime(2026, 3, 21),
        createdAt: DateTime(2026, 3, 21),
      );

      final sanitizado = CarteiraLancamento.sanitizarCamposConcorrente(
        original,
      );

      expect(sanitizado.nomeConcorrente, isNull);
      expect(sanitizado.motivoFechamento, isNull);
      expect(sanitizado.dataFechamento, isNull);
    });

    test('mantém dados de concorrente quando perdido', () {
      final original = CarteiraLancamento(
        id: 'l2',
        userId: 'u1',
        safraId: 's1',
        categoriaId: 'c1',
        clienteId: 'cl1',
        quantidade: 0,
        closedPercent: 0,
        tipoFechamento: TipoFechamento.perdido,
        nomeConcorrente: 'Concorrente Y',
        motivoFechamento: 'Preço',
        dataLancamento: DateTime(2026, 3, 21),
        createdAt: DateTime(2026, 3, 21),
      );

      final sanitizado = CarteiraLancamento.sanitizarCamposConcorrente(
        original,
      );

      expect(sanitizado.nomeConcorrente, 'Concorrente Y');
      expect(sanitizado.motivoFechamento, 'Preço');
    });
  });

  testWidgets('TipoFechamentoToggle opcional permite limpar seleção', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: _ToggleHarness()));

    expect(find.text('Negociação em aberto'), findsOneWidget);

    await tester.tap(find.text('Vendido'));
    await tester.pumpAndSettle();
    expect(find.text('Negociação em aberto'), findsNothing);

    await tester.tap(find.text('Perdido p/ concorrência'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Perdido p/ concorrência'));
    await tester.pumpAndSettle();
    expect(find.text('Negociação em aberto'), findsOneWidget);
  });

  testWidgets('TipoFechamentoToggle obrigatório não limpa ao retocar', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: _ToggleHarness(obrigatorio: true)),
    );

    await tester.tap(find.text('Vendido'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Vendido'));
    await tester.pumpAndSettle();
    expect(find.text('Negociação em aberto'), findsNothing);
  });
}

class _ToggleHarness extends StatefulWidget {
  const _ToggleHarness({this.obrigatorio = false});

  final bool obrigatorio;

  @override
  State<_ToggleHarness> createState() => _ToggleHarnessState();
}

class _ToggleHarnessState extends State<_ToggleHarness> {
  TipoFechamento? _selected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: TipoFechamentoToggle(
        value: _selected,
        obrigatorio: widget.obrigatorio,
        onChanged: (value) => setState(() => _selected = value),
      ),
    );
  }
}
