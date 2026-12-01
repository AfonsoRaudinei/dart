import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261128130000_drawing_sync_quota.sql',
  ).readAsStringSync();

  test('migration define limite, isenção, ocupação e trigger ADR-066', () {
    expect(migration, contains('drawing_sync_quota_limit'));
    expect(migration, contains('drawing_is_exempt'));
    expect(migration, contains('drawing_quota_occupancy'));
    expect(migration, contains('drawings_enforce_sync_quota'));
    expect(migration, contains("status = 'published'"));
    expect(migration, contains('share_fields'));
    expect(migration, contains('drawing_sync_quota_user_is_admin'));
    expect(migration, contains("lower(coalesce(p.role, '')) = 'admin'"));
    expect(migration, contains("raw_app_meta_data->>'role'"));
    expect(migration, isNot(contains("raw_user_meta_data->>'role'")));
  });

  test('limites bronze/prata/ouro e mensagem de erro reconhecida no cliente', () {
    expect(migration, contains('then 500'));
    expect(migration, contains('else 150'));
    expect(migration, contains("'ouro' then null"));
    expect(migration, contains('drawing_sync_quota: quota_exceeded'));
    expect(migration, contains('vinculo_leitura'));
    expect(migration, contains("not like 'vinc\\_%'"));
  });

  test('upsert geométrico: UPDATE ativo não revalida teto', () {
    expect(migration, contains("tg_op = 'UPDATE'"));
    expect(migration, contains('OLD.deleted_at is null and NEW.deleted_at is null'));
  });

  test('upsert PostgREST: INSERT com id já ativo não revalida teto', () {
    expect(migration, contains("tg_op = 'INSERT'"));
    expect(migration, contains('d.deleted_at is null'));
  });

  test('trigger serializa cota por usuário', () {
    expect(migration, contains('pg_advisory_xact_lock'));
    expect(migration, contains('hashtext(NEW.user_id::text)'));
  });

  test('funções auxiliares sem grant público', () {
    expect(migration, contains('revoke execute on function public.drawing_sync_quota_limit'));
    expect(migration, isNot(contains('grant execute on function public.drawing_sync_quota_limit')));
  });
}