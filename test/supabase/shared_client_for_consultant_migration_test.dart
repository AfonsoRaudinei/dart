import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261130230932_shared_client_for_consultant.sql',
  ).readAsStringSync().toLowerCase();
  final corpo = sql.substring(
    sql.indexOf('as \$\$'),
    sql.lastIndexOf('\$\$;'),
  );

  test('não devolve observações nem perfil de atendimento', () {
    expect(corpo, isNot(contains('observacoes')));
    expect(corpo, isNot(contains('perfil_')));
    expect(corpo, isNot(contains('select *')));
    expect(corpo, isNot(contains('c.*')));
  });

  test('exige consultor, vínculo ativo e cliente de quem convidou', () {
    expect(corpo, contains('l.producer_user_id = auth.uid()'));
    expect(corpo, contains("l.status = 'active'"));
    expect(corpo, contains('l.consultor_user_id = c.user_id'));
    expect(corpo, contains("lower(eu.role) = 'consultor'"));
    expect(corpo, contains('c.deleted_at is null'));
  });

  test('só usuário autenticado executa', () {
    expect(sql, contains('from public, anon'));
    expect(sql, contains('to authenticated'));
    expect(sql, contains("set search_path = ''"));
  });
}
