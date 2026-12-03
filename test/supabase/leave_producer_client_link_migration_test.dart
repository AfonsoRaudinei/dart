import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261203143000_leave_producer_client_link.sql',
  ).readAsStringSync().toLowerCase();
  final corpo = sql.substring(sql.indexOf('as \$\$'), sql.lastIndexOf('\$\$;'));

  test('só o destinatário autenticado revoga o próprio vínculo ativo', () {
    expect(corpo, contains('auth.uid() is null'));
    expect(corpo, contains('not_authenticated'));
    expect(corpo, contains('producer_user_id = auth.uid()'));
    expect(corpo, contains("status = 'active'"));
    expect(corpo, contains("status = 'revoked'"));
    expect(corpo, contains('link_not_found'));
    expect(corpo, contains('p_link_id'));
  });

  test('não mexe no cadastro nem no desenho do dono', () {
    expect(corpo, isNot(contains('public.clients')));
    expect(corpo, isNot(contains('public.farms')));
    expect(corpo, isNot(contains('public.fields')));
    expect(corpo, isNot(contains('public.drawings')));
    expect(corpo, isNot(contains('delete from')));
  });

  test('anon não executa', () {
    expect(sql, contains('from public, anon'));
    expect(sql, contains('to authenticated'));
    expect(sql, isNot(contains('to anon')));
    expect(sql, contains("set search_path = ''"));
  });
}
