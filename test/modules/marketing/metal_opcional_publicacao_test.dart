import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/marketing/domain/entities/marketing_case.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/case_tipo.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/marketing_case_status.dart';
import 'package:soloforte_app/modules/marketing/domain/enums/plano_marketing.dart';
import 'package:soloforte_app/modules/marketing/domain/marketing_visibility_policy.dart';
import 'package:soloforte_app/modules/marketing/presentation/providers/marketing_providers.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';

void main() {
  final agora = DateTime.utc(2026, 4, 1, 12);
  final originalLiberado = DateTime.utc(2026, 1, 10, 8);

  MarketingCase caso({
    PlanoMarketing visibilidade = PlanoMarketing.bronze,
    DateTime? liberadoEm,
    DateTime? publicoAte,
    String id = 'case-1',
  }) {
    return MarketingCase(
      id: id,
      tipo: CaseTipo.resultado,
      visibilidade: visibilidade,
      lat: 0,
      lng: 0,
      localizacaoTexto: 'L',
      produtorFazenda: 'F',
      produtoUtilizado: 'P',
      liberadoEm: liberadoEm,
      publicoAte: publicoAte,
      status: MarketingCaseStatus.published,
      criadoEm: agora,
      atualizadoEm: agora,
    );
  }

  UserPlan pago(PlanoTipo tipo) {
    final hoje = DateTime.now();
    return UserPlan(
      id: 'paid',
      userId: 'u1',
      plano: tipo,
      origem: PlanoOrigem.pagamento,
      ativo: true,
      iniciouEm: hoje,
      expiraEm: hoje.add(const Duration(days: 90)),
      criadoEm: hoje,
    );
  }

  group('resolverMetalNaEdicao', () {
    test('sem metal apaga a janela e guarda bronze técnico', () {
      final original = caso(
        visibilidade: PlanoMarketing.ouro,
        liberadoEm: originalLiberado,
        publicoAte: DateTime.utc(2026, 7, 10, 8),
      );
      final resultado = resolverMetalNaEdicao(
        editado: original,
        metalEscolhido: null,
        original: original,
        plano: pago(PlanoTipo.ouro),
        cases: const [],
        seletorTravado: false,
        agora: agora,
      );

      expect(resultado.bloqueado, isFalse);
      expect(resultado.caso.liberadoEm, isNull);
      expect(resultado.caso.publicoAte, isNull);
      expect(
        resultado.caso.visibilidade,
        MarketingVisibilityPolicy.valorTecnicoSemSelecaoUi(),
      );
    });

    test('mesmo metal publicado mantém a janela', () {
      final publicoAte = DateTime.utc(2026, 3, 10, 8);
      final original = caso(
        liberadoEm: originalLiberado,
        publicoAte: publicoAte,
      );
      final resultado = resolverMetalNaEdicao(
        editado: original.copyWith(produtoUtilizado: 'Novo'),
        metalEscolhido: PlanoMarketing.bronze,
        original: original,
        plano: pago(PlanoTipo.bronze),
        cases: const [],
        seletorTravado: false,
        agora: agora,
      );

      expect(resultado.caso.liberadoEm, originalLiberado);
      expect(resultado.caso.publicoAte, publicoAte);
      expect(resultado.caso.produtoUtilizado, 'Novo');
    });

    test('metal novo abre janela nova', () {
      final original = caso(
        liberadoEm: originalLiberado,
        publicoAte: DateTime.utc(2026, 3, 10, 8),
      );
      final resultado = resolverMetalNaEdicao(
        editado: original,
        metalEscolhido: PlanoMarketing.prata,
        original: original,
        plano: pago(PlanoTipo.prata),
        cases: const [],
        seletorTravado: false,
        agora: agora,
      );

      expect(resultado.bloqueado, isFalse);
      expect(resultado.caso.visibilidade, PlanoMarketing.prata);
      expect(resultado.caso.liberadoEm, agora);
      expect(
        resultado.caso.publicoAte,
        MarketingVisibilityPolicy.publicoAteParaMetal(
          PlanoMarketing.prata,
          agora,
        ),
      );
    });

    test('ligar o metal em case privado publica e gasta a lógica de cota', () {
      final original = caso();
      final resultado = resolverMetalNaEdicao(
        editado: original,
        metalEscolhido: PlanoMarketing.bronze,
        original: original,
        plano: pago(PlanoTipo.bronze),
        cases: const [],
        seletorTravado: false,
        agora: agora,
      );

      expect(resultado.bloqueado, isFalse);
      expect(resultado.caso.liberadoEm, agora);
      expect(resultado.caso.publicoAte, isNotNull);
    });

    test('cota cheia bloqueia o metal novo', () {
      final original = caso();
      final cheios = List.generate(
        5,
        (i) => caso(
          id: 'pub-$i',
          liberadoEm: originalLiberado,
          publicoAte: DateTime.utc(2026, 3, 10, 8),
        ),
      );
      final resultado = resolverMetalNaEdicao(
        editado: original,
        metalEscolhido: PlanoMarketing.bronze,
        original: original,
        plano: pago(PlanoTipo.bronze),
        cases: cheios,
        seletorTravado: false,
        agora: agora,
      );

      expect(resultado.bloqueado, isTrue);
      expect(resultado.limite, 5);
      expect(resultado.metal, 'bronze');
      expect(resultado.caso.liberadoEm, isNull);
    });

    test('seletor travado não apaga janela já publicada', () {
      final original = caso(
        visibilidade: PlanoMarketing.ouro,
        liberadoEm: originalLiberado,
        publicoAte: DateTime.utc(2026, 7, 10, 8),
      );
      final resultado = resolverMetalNaEdicao(
        editado: original.copyWith(
          visibilidade: PlanoMarketing.bronze,
          clearLiberadoEm: true,
          clearPublicoAte: true,
        ),
        metalEscolhido: null,
        original: original,
        plano: UserPlan.free(userId: 'u1'),
        cases: const [],
        seletorTravado: true,
        agora: agora,
      );

      expect(resultado.caso.visibilidade, PlanoMarketing.ouro);
      expect(resultado.caso.liberadoEm, originalLiberado);
      expect(resultado.caso.publicoAte, DateTime.utc(2026, 7, 10, 8));
    });
  });

  group('marketingCaseComLiberacaoSeElegivel sem metal', () {
    test('plano pago não abre janela quando publicarParaOutros é falso', () {
      final salvo = marketingCaseComLiberacaoSeElegivel(
        marketingCase: caso(),
        plano: pago(PlanoTipo.ouro),
        skipPlanLimit: false,
        publicarParaOutros: false,
      );
      expect(salvo.liberadoEm, isNull);
      expect(salvo.publicoAte, isNull);
      expect(salvo.status, MarketingCaseStatus.published);
    });
  });
}
