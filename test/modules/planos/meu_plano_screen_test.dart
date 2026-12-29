import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/planos/data/services/loja_compra_gateway.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/domain/plano_cache_unavailable_exception.dart';
import 'package:soloforte_app/modules/planos/presentation/providers/plano_providers.dart';
import 'package:soloforte_app/modules/planos/presentation/screens/meu_plano_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

class _FakeLoja extends LojaCompraGateway {
  _FakeLoja(this.vitrine);

  LojaVitrine vitrine;
  final comprados = <String>[];
  var carregamentos = 0;

  @override
  Stream<LojaCompraAviso> get avisos => const Stream.empty();

  @override
  Future<LojaVitrine> carregar() async {
    carregamentos += 1;
    return vitrine;
  }

  @override
  Future<void> comprar(String productId) async {
    comprados.add(productId);
  }

  @override
  Future<void> restaurar() async {}

  @override
  void dispose() {}
}

UserPlan _paidBronze() {
  final now = DateTime.now();
  return UserPlan(
    id: 'plan-1',
    userId: 'u',
    plano: PlanoTipo.bronze,
    origem: PlanoOrigem.pagamento,
    ativo: true,
    iniciouEm: now,
    expiraEm: now.add(const Duration(days: 90)),
    paymentId: 'tx-1',
    criadoEm: now,
  );
}

UserPlan _paidTipo(PlanoTipo tipo, {required String id}) {
  final now = DateTime.now();
  return UserPlan(
    id: id,
    userId: 'u',
    plano: tipo,
    origem: PlanoOrigem.pagamento,
    ativo: true,
    iniciouEm: now,
    expiraEm: now.add(const Duration(days: 90)),
    paymentId: 'tx-$id',
    criadoEm: now,
  );
}

UserPlan _expiredBronze() {
  final now = DateTime.now();
  return UserPlan(
    id: 'plan-exp',
    userId: 'u',
    plano: PlanoTipo.bronze,
    origem: PlanoOrigem.pagamento,
    ativo: true,
    iniciouEm: now.subtract(const Duration(days: 120)),
    expiraEm: now.subtract(const Duration(days: 1)),
    paymentId: 'tx-old',
    criadoEm: now.subtract(const Duration(days: 120)),
  );
}

class _ThrowingLoja extends LojaCompraGateway {
  @override
  Stream<LojaCompraAviso> get avisos => const Stream.empty();

  @override
  Future<LojaVitrine> carregar() async {
    throw StateError('loja indisponível');
  }

  @override
  Future<void> comprar(String productId) async {}

  @override
  Future<void> restaurar() async {}

  @override
  void dispose() {}
}

const _textoProdutoIndisponivel =
    'Este plano ainda não está disponível na loja. '
    'Tente atualizar em instantes.';

const _vitrineTresPlanos = LojaVitrine(
  disponivel: true,
  produtos: [
    LojaProduto(
      productId: 'soloforte_plano_bronze',
      titulo: 'Bronze',
      preco: r'R$ 49,90',
      prazo: '3 meses',
    ),
    LojaProduto(
      productId: 'soloforte_plano_prata',
      titulo: 'Prata',
      preco: r'R$ 79,90',
      prazo: '6 meses',
    ),
    LojaProduto(
      productId: 'soloforte_plano_ouro',
      titulo: 'Ouro',
      preco: r'R$ 119,90',
      prazo: '12 meses',
    ),
  ],
);

Future<void> _pumpMeuPlano(
  WidgetTester tester, {
  required LojaCompraGateway loja,
  required UserPlan plano,
}) async {
  tester.view.physicalSize = const Size(400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        lojaCompraGatewayProvider.overrideWithValue(loja),
        planoAtivoProvider.overrideWith((ref) async => plano),
        meuCodigoIndicacaoProvider.overrideWith((ref) async => null),
      ],
      child: const MaterialApp(home: MeuPlanoScreen()),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('plano gratuito mostra Sem plano pago e preço como compra', (
    tester,
  ) async {
    final loja = _FakeLoja(_vitrineTresPlanos);
    await _pumpMeuPlano(
      tester,
      loja: loja,
      plano: UserPlan.free(userId: 'u'),
    );

    expect(find.text('Sem plano pago'), findsOneWidget);
    expect(find.text('via Pagamento'), findsNothing);
    expect(find.text('Sem expiração'), findsNothing);
    expect(find.text('Atual'), findsNothing);
    expect(find.text('Mudar'), findsNothing);
    expect(find.text(r'R$ 49,90'), findsNothing);

    await tester.tap(find.text('Bronze'));
    await tester.pump();

    expect(find.text(r'R$ 49,90 · 3 meses · pagamento único'), findsOneWidget);
    expect(find.text(r'Comprar · R$ 49,90'), findsOneWidget);
    expect(find.text('Mudar'), findsNothing);
    final alvo = tester.getSize(find.byKey(const Key('meu_plano_comprar')));
    expect(alvo.height, greaterThanOrEqualTo(44));
    await tester.ensureVisible(find.text(r'Comprar · R$ 49,90'));
    await tester.tap(find.text(r'Comprar · R$ 49,90'));
    await tester.pump();
    expect(loja.comprados, ['soloforte_plano_bronze']);
  });

  testWidgets('plano pago bronze mostra Atual e Mudar nos demais', (
    tester,
  ) async {
    final loja = _FakeLoja(_vitrineTresPlanos);
    await _pumpMeuPlano(tester, loja: loja, plano: _paidBronze());
    await tester.pumpAndSettle();

    expect(find.text('Plano Bronze'), findsOneWidget);
    expect(find.text('Atual'), findsOneWidget);
    expect(find.text('Mudar'), findsNothing);
    expect(find.text(r'R$ 49,90'), findsNothing);

    await tester.tap(find.text('Prata'));
    await tester.pump();
    expect(find.text('Mudar'), findsOneWidget);
    await tester.ensureVisible(find.text('Mudar'));
    await tester.tap(find.text('Mudar'));
    await tester.pump();
    expect(loja.comprados, ['soloforte_plano_prata']);
  });

  testWidgets('plano bronze expirado não mostra Atual e permite recompra', (
    tester,
  ) async {
    final loja = _FakeLoja(_vitrineTresPlanos);
    await _pumpMeuPlano(tester, loja: loja, plano: _expiredBronze());
    await tester.pumpAndSettle();

    expect(find.text('Atual'), findsNothing);
    expect(find.text(r'Comprar · R$ 49,90'), findsOneWidget);
    expect(find.text('Mudar'), findsNothing);

    await tester.tap(find.text('Prata'));
    await tester.pump();
    expect(find.text('Mudar'), findsOneWidget);
    expect(find.text(r'Comprar · R$ 49,90'), findsNothing);

    await tester.tap(find.text('Ouro'));
    await tester.pump();
    expect(find.text('Mudar'), findsOneWidget);
  });

  testWidgets('falha ao carregar loja não fica em loading eterno', (
    tester,
  ) async {
    await _pumpMeuPlano(
      tester,
      loja: _ThrowingLoja(),
      plano: UserPlan.free(userId: 'u'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.text('A loja não tem planos disponíveis para compra neste momento.'),
      findsNothing,
    );

    await tester.tap(find.text('Bronze'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(_textoProdutoIndisponivel), findsOneWidget);
    expect(find.byKey(const Key('meu_plano_recarregar_loja')), findsOneWidget);
    expect(find.text('Restaurar compras'), findsNothing);
  });

  testWidgets('loja sem produtos não mostra preço', (tester) async {
    final loja = _FakeLoja(LojaVitrine.indisponivel);
    await _pumpMeuPlano(
      tester,
      loja: loja,
      plano: UserPlan.free(userId: 'u'),
    );

    expect(find.textContaining(r'R$'), findsNothing);
    expect(find.text('Restaurar compras'), findsNothing);
    expect(find.text('Grátis'), findsNWidgets(2));
    expect(find.textContaining('só para você'), findsOneWidget);
  });

  testWidgets('produto da loja disponível não mostra aviso de indisponível', (
    tester,
  ) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(_vitrineTresPlanos),
      plano: UserPlan.free(userId: 'u'),
    );
    await tester.tap(find.text('Bronze'));
    await tester.pump();

    expect(
      find.byKey(const Key('meu_plano_motivo_indisponivel')),
      findsNothing,
    );
    expect(find.byKey(const Key('meu_plano_recarregar_loja')), findsNothing);
    expect(find.text('Restaurar compras'), findsOneWidget);
  });

  testWidgets(
    'vitrine sem produtos mostra linha do plano, compra desabilitada e '
    'Atualizar planos recarrega',
    (tester) async {
      final loja = _FakeLoja(
        const LojaVitrine(
          disponivel: true,
          produtos: [],
          motivoIndisponivel: LojaMotivoIndisponivel.produtosNaoEncontrados,
        ),
      );
      await _pumpMeuPlano(
        tester,
        loja: loja,
        plano: UserPlan.free(userId: 'u'),
      );
      await tester.tap(find.text('Prata'));
      await tester.pump();

      expect(find.text('Prata'), findsNWidgets(3));
      expect(find.text('6 meses · pagamento único'), findsOneWidget);
      expect(find.text(_textoProdutoIndisponivel), findsOneWidget);
      expect(find.textContaining(r'R$'), findsNothing);
      expect(find.text('Restaurar compras'), findsOneWidget);
      final botao = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('meu_plano_comprar')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(botao.onPressed, isNull);
      expect(loja.carregamentos, 1);

      loja.vitrine = _vitrineTresPlanos;
      await tester.ensureVisible(
        find.byKey(const Key('meu_plano_recarregar_loja')),
      );
      await tester.tap(find.byKey(const Key('meu_plano_recarregar_loja')));
      await tester.pumpAndSettle();

      expect(loja.carregamentos, 2);
      expect(find.byKey(const Key('meu_plano_recarregar_loja')), findsNothing);
      expect(find.text(r'Comprar · R$ 79,90'), findsOneWidget);
    },
  );

  testWidgets('loja fechada mostra motivo e não oferece restaurar', (
    tester,
  ) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(LojaVitrine.indisponivel),
      plano: UserPlan.free(userId: 'u'),
    );
    await tester.tap(find.text('Ouro'));
    await tester.pump();

    expect(
      find.text(
        'A loja não está disponível neste aparelho. '
        'Verifique sua conexão e conta da loja.',
      ),
      findsOneWidget,
    );
    expect(find.text(_textoProdutoIndisponivel), findsNothing);
    expect(find.text('Restaurar compras'), findsNothing);
    expect(find.byKey(const Key('meu_plano_recarregar_loja')), findsOneWidget);
    expect(find.textContaining(r'R$'), findsNothing);
  });

  testWidgets('plano pago ativo sem produto da loja não oferece Mudar', (
    tester,
  ) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(
        const LojaVitrine(
          disponivel: true,
          produtos: [],
          motivoIndisponivel: LojaMotivoIndisponivel.erroConsulta,
        ),
      ),
      plano: _paidBronze(),
    );
    await tester.pumpAndSettle();
    expect(find.text('Atual'), findsOneWidget);
    expect(find.byKey(const Key('meu_plano_recarregar_loja')), findsNothing);

    await tester.tap(find.text('Prata'));
    await tester.pump();
    expect(find.text(_textoProdutoIndisponivel), findsOneWidget);
    expect(find.textContaining(r'R$'), findsNothing);
    final mudar = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Mudar'),
    );
    expect(mudar.onPressed, isNull);
  });

  testWidgets('menu descreve o plano tocado', (tester) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(LojaVitrine.indisponivel),
      plano: UserPlan.free(userId: 'u'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Comece sem custo.'), findsOneWidget);
    expect(
      find.text(
        'Compartilhar ocorrências e cases com o vínculo é exclusivo dos planos pagos.',
      ),
      findsOneWidget,
    );
    expect(find.text('3 meses · preço na loja ao comprar'), findsNothing);

    await tester.tap(find.text('Bronze'));
    await tester.pump();
    expect(find.text('3 meses · preço na loja ao comprar'), findsOneWidget);
    expect(
      find.text('A cada 5 indicações, você sobe para o Prata.'),
      findsOneWidget,
    );
    expect(
      find.text('Compartilhe ocorrências diretamente com seu vínculo.'),
      findsOneWidget,
    );
    expect(find.text('Restaurar compras'), findsNothing);

    await tester.tap(find.text('Prata'));
    await tester.pump();
    expect(find.text('6 meses · preço na loja ao comprar'), findsOneWidget);
    expect(
      find.text('A cada 10 indicações, você sobe para o Ouro.'),
      findsOneWidget,
    );
    expect(
      find.text('Compartilhe cases e ocorrências com seu vínculo.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Ouro'));
    await tester.pump();
    expect(find.text('12 meses · preço na loja ao comprar'), findsOneWidget);
    expect(
      find.text('Pin visível para todos, até sem login, a partir do zoom 8.'),
      findsOneWidget,
    );
    expect(find.text('NDVI com maior nível de detalhe.'), findsOneWidget);
    expect(
      find.text('Compartilhe ocorrências com seu vínculo.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Seu logo e sua arte no topo dos relatórios (HTML, PDF e PowerPoint).',
      ),
      findsOneWidget,
    );
  });

  testWidgets('card de vantagens tem bullets 3D e sombra leve', (tester) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(LojaVitrine.indisponivel),
      plano: UserPlan.free(userId: 'u'),
    );
    await tester.pumpAndSettle();

    // Grátis: tagline sem bullet + 6 benefícios com bullet (incl. talhões
    // na nuvem e marca nos relatórios, ADR-012 Adendo 3).
    expect(find.byKey(const Key('meuPlanoVantagemBullet')), findsNWidgets(6));
    expect(
      find.text(
        'Relatórios saem com a marca SoloForte. Seu logo e sua arte no topo são dos planos pagos.',
      ),
      findsOneWidget,
    );
    final card = tester.widget<Container>(
      find.byKey(const Key('meuPlanoVantagensCard')),
    );
    final decoracao = card.decoration! as BoxDecoration;
    expect(decoracao.boxShadow, isNotEmpty);
    expect(decoracao.gradient, isNotNull);

    await tester.tap(find.text('Ouro'));
    await tester.pumpAndSettle();
    // Ouro: preço + tagline sem bullet + 7 benefícios com bullet (incl.
    // talhões na nuvem e marca nos relatórios).
    expect(find.byKey(const Key('meuPlanoVantagemBullet')), findsNWidgets(7));
  });

  testWidgets('conta prata começa em Prata e esconde os outros preços', (
    tester,
  ) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(_vitrineTresPlanos),
      plano: _paidTipo(PlanoTipo.prata, id: 'plan-prata'),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Pin visível para qualquer usuário logado, a partir do zoom 12.',
      ),
      findsOneWidget,
    );
    expect(find.text('Atual'), findsOneWidget);
    expect(find.text(r'R$ 79,90'), findsNothing);
    expect(find.text(r'R$ 49,90'), findsNothing);
    expect(find.text('Mudar'), findsNothing);
  });

  testWidgets('conta ouro começa em Ouro e esconde os outros preços', (
    tester,
  ) async {
    await _pumpMeuPlano(
      tester,
      loja: _FakeLoja(_vitrineTresPlanos),
      plano: _paidTipo(PlanoTipo.ouro, id: 'plan-ouro'),
    );
    await tester.pumpAndSettle();

    expect(find.text('NDVI com maior nível de detalhe.'), findsOneWidget);
    expect(find.text('Atual'), findsOneWidget);
    expect(find.text(r'R$ 119,90'), findsNothing);
    expect(find.text('Mudar'), findsNothing);
  });

  group('erro ao carregar plano', () {
    Future<void> pumpErro(
      WidgetTester tester,
      Object error,
      List<int> loads,
    ) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            lojaCompraGatewayProvider.overrideWithValue(
              _FakeLoja(_vitrineTresPlanos),
            ),
            planoAtivoProvider.overrideWith((ref) async {
              loads.add(loads.length + 1);
              if (loads.length == 1) throw error;
              return _paidBronze();
            }),
            meuCodigoIndicacaoProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(home: MeuPlanoScreen()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('erro de rede mostra mensagem amigável e recarrega', (
      tester,
    ) async {
      final loads = <int>[];
      await pumpErro(
        tester,
        const PlanoCacheUnavailableException(expired: false),
        loads,
      );

      expect(
        find.text(
          'Não foi possível carregar seu plano agora. '
          'Verifique a conexão e tente novamente.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Erro ao carregar plano'), findsNothing);
      expect(find.textContaining('Conecte-se'), findsNothing);
      expect(find.text('Tentar novamente'), findsOneWidget);

      await tester.tap(find.text('Tentar novamente'));
      await tester.pumpAndSettle();

      expect(loads.length, 2);
      expect(find.text('Tentar novamente'), findsNothing);
      expect(find.text('Atual'), findsOneWidget);
    });

    testWidgets('erro de sessão mostra mensagem de renovação', (tester) async {
      final loads = <int>[];
      await pumpErro(tester, const AuthException('JWT expired'), loads);

      expect(
        find.text('Sua sessão precisa ser renovada. Tente novamente.'),
        findsOneWidget,
      );
      expect(find.textContaining('JWT'), findsNothing);
      expect(find.text('Tentar novamente'), findsOneWidget);
    });
  });
}
