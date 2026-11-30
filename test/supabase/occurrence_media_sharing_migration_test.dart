import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261130171115_occurrence_media_sharing.sql',
  ).readAsStringSync().toLowerCase();

  test('bucket de fotos é privado', () {
    expect(sql, contains("'occurrence-photos',\n  false,"));
    expect(sql, isNot(contains('to public')));
    expect(sql, isNot(contains('to anon')));
  });

  test('gravar, alterar e apagar exigem a pasta do próprio usuário', () {
    for (final operacao in ['insert', 'update', 'delete']) {
      final inicio = sql.indexOf('create policy "occurrence photos $operacao');
      final trecho = sql.substring(inicio, sql.indexOf(';', inicio));

      expect(
        trecho,
        contains('(storage.foldername(objects.name))[1] = auth.uid()::text'),
      );
      expect(trecho, isNot(contains('public.occurrences')));
    }
  });

  test('leitura compartilhada segue a RLS de occurrences', () {
    expect('from public.occurrences o'.allMatches(sql), hasLength(2));
    expect('o.deleted_at is null'.allMatches(sql), hasLength(2));
    expect(sql, isNot(contains('security definer')));
    expect(sql, isNot(contains('foldername(name)')));
  });
}
