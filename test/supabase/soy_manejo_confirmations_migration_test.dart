import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261130130850_soy_manejo_confirmations.sql',
  ).readAsStringSync().toLowerCase();

  test('só leitura e inclusão: sem update nem delete', () {
    expect(sql, contains('enable row level security'));
    expect(
      sql,
      contains(
        'grant select, insert on public.soy_manejo_confirmations to authenticated',
      ),
    );
    expect(sql, isNot(contains('for update')));
    expect(sql, isNot(contains('for delete')));
    expect(sql, isNot(contains('for all')));
  });

  test('acesso é do dono do talhão ou de vínculo ativo com talhões', () {
    expect(sql, contains('d.user_id = auth.uid()'));
    expect(sql, contains("l.status = 'active'"));
    expect(sql, contains('l.share_fields'));
    expect(sql, contains('answered_by = auth.uid()'));
  });

  test('autor, nome e papel são preenchidos pelo servidor', () {
    expect(sql, contains('new.answered_by := auth.uid()'));
    expect(sql, contains('from public.perfis'));
    expect(sql, contains('before insert on public.soy_manejo_confirmations'));
    expect(
      sql,
      contains(
        'revoke all on function public.fill_soy_manejo_author()\n'
        '  from public, anon, authenticated',
      ),
    );
  });
}
