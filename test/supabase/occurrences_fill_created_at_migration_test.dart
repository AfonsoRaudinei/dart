import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261130095045_occurrences_fill_created_at.sql',
  ).readAsStringSync().toLowerCase();

  test('só preenche created_at quando o app não envia', () {
    expect(sql, contains('if new.created_at is null then'));
    expect(sql, contains('coalesce(new.updated_at, now())'));
  });

  test('age só na inserção, sem reescrever linhas existentes', () {
    expect(sql, contains('before insert on public.occurrences'));
    expect(sql, isNot(contains('before update')));
    expect(sql, isNot(contains('update public.occurrences')));
  });
}
