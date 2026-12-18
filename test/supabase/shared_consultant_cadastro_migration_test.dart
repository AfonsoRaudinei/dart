import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261217213000_shared_consultant_cadastro.sql',
  ).readAsStringSync().toLowerCase();
  final corpo = sql.substring(sql.indexOf('as \$\$'), sql.lastIndexOf('\$\$;'));

  test('não devolve perfil de atendimento', () {
    expect(corpo, isNot(contains('perfil_')));
    expect(corpo, isNot(contains('select *')));
    expect(corpo, isNot(contains('c.*')));
  });

  test('devolve observações e exige consultor vinculado', () {
    expect(corpo, contains('observacoes'));
    expect(corpo, contains('l.producer_user_id = auth.uid()'));
    expect(corpo, contains("l.status = 'active'"));
    expect(corpo, contains("lower(eu.role) = 'consultor'"));
  });

  test('libera culturas e não remove a policy antiga de clients', () {
    expect(sql, contains('client_culturas_select_linked_consultant'));
    expect(
      sql,
      isNot(contains('drop policy if exists "clients_select_linked_producer"')),
    );
    expect(sql, contains('from public, anon'));
    expect(sql, contains('to authenticated'));
    expect(sql, contains("set search_path = ''"));
  });

  test('produtor lê talhão com fazenda de ocorrência ou de mapa', () {
    expect(sql, contains('fields_select_linked_producer'));
    expect(sql, contains('(l.share_fields or l.share_occurrences)'));
  });
}
