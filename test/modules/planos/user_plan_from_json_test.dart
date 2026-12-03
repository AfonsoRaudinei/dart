import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';

void main() {
  group('UserPlan.fromJson expira_em', () {
    test('nulo carrega Ouro ativo sem expiração', () {
      final plan = UserPlan.fromJson(_ouroAtivo(expiraEm: null));

      expect(plan.plano, PlanoTipo.ouro);
      expect(plan.ativo, isTrue);
      expect(plan.expiraEm, DateTime(9999));
      expect(plan.isIndefinite, isTrue);
      expect(plan.diasRestantesLabel, 'Sem expiração');
      expect(plan.expirado, isFalse);
      expect(plan.ocultaPinsMarketingNoMapa, isFalse);
    });

    test('chave ausente equivale a sem expiração', () {
      final json = _ouroAtivo();
      json.remove('expira_em');

      final plan = UserPlan.fromJson(json);

      expect(plan.expiraEm, DateTime(9999));
      expect(plan.isIndefinite, isTrue);
      expect(plan.diasRestantesLabel, 'Sem expiração');
      expect(plan.expirado, isFalse);
      expect(plan.ocultaPinsMarketingNoMapa, isFalse);
    });

    test('string ISO continua DateTime.parse', () {
      const iso = '2028-03-01T15:30:00.000Z';
      final plan = UserPlan.fromJson(_ouroAtivo(expiraEm: iso));

      expect(plan.expiraEm, DateTime.parse(iso));
      expect(plan.isIndefinite, isFalse);
      expect(plan.expirado, isFalse);
    });

    test('roundtrip de expira_em nulo permanece sem expiração', () {
      final original = UserPlan.fromJson(_ouroAtivo(expiraEm: null));
      final again = UserPlan.fromJson(original.toJson());

      expect(again.isIndefinite, isTrue);
      expect(again.diasRestantesLabel, 'Sem expiração');
      expect(again.plano, PlanoTipo.ouro);
      expect(again.expirado, isFalse);
      expect(again.expiraEm.year, 9999);
    });

    test('string vazia continua lançando', () {
      expect(
        () => UserPlan.fromJson(_ouroAtivo(expiraEm: '')),
        throwsFormatException,
      );
    });

    test('tipo errado continua lançando', () {
      expect(
        () => UserPlan.fromJson(_ouroAtivo(expiraEm: 1)),
        throwsA(isA<TypeError>()),
      );
    });

    test('iniciou_em nulo continua lançando', () {
      final json = _ouroAtivo(expiraEm: null);
      json['iniciou_em'] = null;

      expect(() => UserPlan.fromJson(json), throwsA(isA<TypeError>()));
    });

    test('criado_em nulo continua lançando', () {
      final json = _ouroAtivo(expiraEm: null);
      json['criado_em'] = null;

      expect(() => UserPlan.fromJson(json), throwsA(isA<TypeError>()));
    });

    test('origem inválida continua lançando', () {
      final json = _ouroAtivo(expiraEm: null);
      json['origem'] = 'cortesia';

      expect(() => UserPlan.fromJson(json), throwsArgumentError);
    });
  });

  group('UserPlan.free', () {
    test('continua no sentinela ano 9999', () {
      final plan = UserPlan.free(userId: 'u1');

      expect(plan.expiraEm, DateTime(9999));
      expect(plan.isIndefinite, isTrue);
      expect(plan.diasRestantesLabel, 'Sem expiração');
    });
  });
}

Map<String, dynamic> _ouroAtivo({Object? expiraEm}) {
  return {
    'id': 'plan-ouro-1',
    'user_id': 'user-1',
    'plano': 'ouro',
    'origem': 'pagamento',
    'ativo': true,
    'iniciou_em': '2026-01-01T00:00:00.000Z',
    'expira_em': expiraEm,
    'payment_id': 'pay-1',
    'criado_em': '2026-01-01T00:00:00.000Z',
    'is_admin': false,
  };
}
