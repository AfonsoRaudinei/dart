import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Camada 4 — docs de agente devem citar proibição de escrita em `drawings`.
///
/// CI: `arch_check` REGRA-AGENTE-DRAWINGS-1.

void main() {
  final repoRoot = Directory.current;

  final docPaths = <String>[
    'AGENTS.md',
    '.agent/AGENT_REGRAS.md',
    'lib/modules/drawing/AGENTS.md',
  ];

  group('REGRA-AGENTE-DRAWINGS-1 — documentação', () {
    for (final relative in docPaths) {
      test('$relative cita a regra e proíbe escrita em drawings', () {
        final file = File('${repoRoot.path}/$relative');
        expect(file.existsSync(), isTrue, reason: '$relative ausente');

        final content = file.readAsStringSync();
        expect(
          content,
          contains('REGRA-AGENTE-DRAWINGS-1'),
          reason: '$relative sem REGRA-AGENTE-DRAWINGS-1',
        );
        expect(
          content.toLowerCase(),
          anyOf(
            contains('drawings'),
            contains('gravar em `drawings`'),
          ),
          reason: '$relative não menciona drawings',
        );
        expect(
          content.toLowerCase(),
          anyOf(
            contains('pedido explícito'),
            contains('pedido explicito'),
            contains('sem pedido'),
          ),
          reason: '$relative não proíbe escrita sem pedido do Raudinei',
        );
      });
    }
  });
}