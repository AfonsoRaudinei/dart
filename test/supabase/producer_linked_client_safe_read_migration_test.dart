import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const phase1 =
      'supabase/migrations/20261130012704_producer_linked_client_safe_read.sql';
  const phase2 = 'supabase/pending/producer_linked_client_drop_row_read.sql';

  String code(String path) => File(path)
      .readAsLinesSync()
      .where((line) => !line.trimLeft().startsWith('--'))
      .join('\n')
      .toLowerCase();

  test('a função exige vínculo ativo do usuário e não vale para anon', () {
    final sql = code(phase1);
    expect(sql, contains('security definer'));
    expect(sql, contains("set search_path = ''"));
    expect(sql, contains('l.producer_user_id = auth.uid()'));
    expect(sql, contains("l.status = 'active'"));
    expect(sql, contains('from public, anon'));
  });

  test('a função não devolve dados internos do consultor', () {
    final sql = code(phase1);
    expect(sql, isNot(contains('perfil_')));
    expect(sql, isNot(contains('observac')));
    expect(sql, isNot(contains('select *')));
    expect(sql, isNot(contains('c.*')));
  });

  test('a fase 1 mantém a policy e a fase 2 fica fora de migrations', () {
    expect(code(phase1), isNot(contains('drop policy')));
    expect(code(phase2), contains('drop policy'));
    final pushed = Directory('supabase/migrations')
        .listSync()
        .whereType<File>()
        .where(
          (file) =>
              file.uri.pathSegments.last.compareTo('20261130012704') >= 0 &&
              file.readAsStringSync().contains(
                'drop policy if exists "clients_select_linked_producer"',
              ),
        );
    expect(pushed, isEmpty);
  });
}
