import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261229100000_marketing_case_views.sql',
  ).readAsStringSync();
  final register = migration.substring(
    migration.indexOf('function public.register_marketing_case_view('),
    migration.indexOf('function public.get_marketing_case_audience('),
  );
  final audience = migration.substring(
    migration.indexOf('function public.get_marketing_case_audience('),
  );

  test('tabela fechada: RLS sem policy e sem grant direto', () {
    expect(migration, contains('enable row level security'));
    expect(migration, isNot(contains('create policy')));
    expect(
      migration,
      contains(
        'revoke all on table public.marketing_case_views '
        'from public, anon, authenticated;',
      ),
    );
    expect(
      migration,
      contains('references public.marketing_cases(id) on delete cascade'),
    );
    expect(
      migration,
      contains(
        'viewer_user_id  uuid references auth.users(id) on delete cascade',
      ),
    );
  });

  test('uma linha por pessoa logada e uma por aparelho anônimo', () {
    expect(migration, contains('(case_id, viewer_user_id)\n  where'));
    expect(migration, contains('(case_id, device_id)\n  where'));
    expect(migration, contains('where viewer_user_id is not null;'));
    expect(migration, contains('where viewer_user_id is null;'));
  });

  test('funções security definer com search_path vazio e grants mínimos', () {
    expect('security definer'.allMatches(migration), hasLength(2));
    expect("set search_path = ''".allMatches(migration), hasLength(2));
    expect(
      migration,
      contains(
        'revoke all on function public.register_marketing_case_view(uuid, uuid) '
        'from public;',
      ),
    );
    expect(register, contains('to anon, authenticated;'));
    expect(
      audience,
      contains(
        'revoke all on function public.get_marketing_case_audience(uuid) '
        'from public, anon;',
      ),
    );
    expect(audience, contains('(uuid) to authenticated;'));
    expect(audience, isNot(contains('to anon')));
  });

  test('registro: identidade só de auth.uid e case publicado', () {
    expect(register, contains('v_uid          uuid := auth.uid();'));
    expect(register, contains("mc.status = 'published'"));
    expect(register, contains('mc.ativo is true'));
    expect(register, contains('mc.deletado_em is null'));
  });

  test('anônimo só em Ouro liberado e dentro da janela', () {
    expect(register, contains("v_visibilidade is distinct from 'ouro'"));
    expect(register, contains('or v_liberado_em is null'));
    expect(register, contains('v_publico_ate <= now()'));
    expect(register, contains('and v.viewer_user_id is not null'));
  });

  test('login no mesmo aparelho absorve a linha anônima', () {
    expect(register, contains('delete from public.marketing_case_views'));
    expect(register, contains('returning v.first_viewed_at into v_first;'));
    expect(register, contains('coalesce(v_first, now())'));
    expect(
      register,
      contains('v_uid is distinct from v_owner and v_liberado_em is null'),
    );
  });

  test('audiência só para o autor, sem a linha dele e sem e-mail', () {
    expect(audience, contains('stable'));
    expect(audience, contains('v_owner is distinct from v_uid'));
    expect(audience, contains('return null;'));
    expect(audience, contains('v.viewer_user_id is distinct from v_owner'));
    expect(audience, contains("p.name not like '%@%'"));
    expect(audience, contains("->>'full_name' not like '%@%'"));
    expect(audience, contains("'Usuário sem nome'"));
    expect(audience, isNot(contains('u.email')));
    expect(audience, isNot(contains('phone')));
  });
}
