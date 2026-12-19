import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261219180000_marketing_cases_preserva_fotos_extras.sql',
  ).readAsStringSync().toLowerCase();

  test('só repõe quando a chave não veio, na comparação de mesmo id', () {
    expect(sql, contains("not jsonb_exists(n.item, 'fotos_extras')"));
    expect(sql, contains("o.item ->> 'id' = n.item ->> 'id'"));
  });

  test('age só no update do JSON e nunca impede o save', () {
    expect(
      sql,
      contains('before update of avaliacoes_json on public.marketing_cases'),
    );
    expect(sql, contains('when data_exception then'));
    expect(sql, isNot(contains('update public.marketing_cases')));
    expect(sql, isNot(contains('security definer')));
  });
}
