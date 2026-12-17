import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261205230000_consultant_recipient_occurrence_read.sql',
  ).readAsStringSync();

  test('RPC e policy liberam o destinatário pelo papel, não só pelo plano', () {
    expect(
      RegExp(
        r'and public\.vinculo_destinatario_pode_ver_ocorrencias\(\)',
      ).allMatches(migration).length,
      2,
    );
    expect(
      migration,
      isNot(contains('consultor_pode_compartilhar_ocorrencias(auth.uid())\n')),
    );
    expect(migration, contains("lower(btrim(p.role)) = 'consultor'"));
  });

  test('quem compartilha continua precisando de Bronze+', () {
    expect(
      RegExp(
        r'consultor_pode_compartilhar_ocorrencias\(link\.consultor_user_id\)',
      ).allMatches(migration).length,
      2,
    );
    expect(migration, contains('link.share_occurrences'));
    expect(migration, contains("link.status = 'active'"));
  });

  test('papel do perfil fica travado para a chamada direta do app', () {
    expect(
      migration,
      contains('before insert or update or delete on public.perfis'),
    );
    expect(
      migration,
      contains("current_user not in ('authenticated', 'anon')"),
    );
    expect(migration, contains('role_change_not_allowed'));
    expect(migration, contains('perfil_delete_not_allowed'));
    // current_user só identifica quem chamou sem security definer.
    final trigger = migration.substring(
      migration.indexOf('function public.protect_perfis_role()'),
      migration.indexOf('drop trigger if exists protect_perfis_role'),
    );
    expect(trigger, isNot(contains('\nsecurity definer')));
  });

  test('migration não altera dados', () {
    expect(migration, isNot(contains('update public.')));
    expect(migration, isNot(contains('delete from')));
    expect(migration, isNot(contains('insert into')));
  });
}
