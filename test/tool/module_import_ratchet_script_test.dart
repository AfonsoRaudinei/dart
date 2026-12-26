import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Testa `tool/module_import_ratchet_check.sh` numa árvore `lib/` temporária.
void main() {
  late Directory tmp;

  void write(String path, String content) {
    File('${tmp.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  ProcessResult run() => Process.runSync('bash', [
    '${tmp.path}/tool/module_import_ratchet_check.sh',
  ]);

  void allow(List<String> entries) => write(
    'tool/module_import_legacy_allowlist.txt',
    '# cabeçalho\n${entries.join('\n')}\n',
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('module_ratchet_test_');
    write(
      'tool/module_import_ratchet_check.sh',
      File('tool/module_import_ratchet_check.sh').readAsStringSync(),
    );
    Process.runSync('chmod', [
      '+x',
      '${tmp.path}/tool/module_import_ratchet_check.sh',
    ]);
    allow([]);
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  const entry = 'lib/modules/a/x.dart -> lib/modules/b/y.dart';

  for (final form in {
    'package': "import 'package:soloforte_app/modules/b/y.dart';",
    'relativo': "import '../b/y.dart';",
    'export': "export '../b/y.dart' show Y;",
    'condicional':
        "import 'stub.dart'\n    if (dart.library.io) '../b/y.dart';",
    'metadata': "@Deprecated('x') import '../b/y.dart';",
    'metadata com ) na string':
        "@Deprecated('use foo()') import '../b/y.dart';",
    'export com metadata e ) na string':
        "@Deprecated('use foo()') export '../b/y.dart';",
    'metadata aspas duplas com )':
        '@Deprecated("use foo()") import \'../b/y.dart\';',
    'metadata com escape na string':
        r"@Deprecated('it\'s foo()') import '../b/y.dart';",
    'metadata aspas duplas com escape':
        r'''@Deprecated("say \"foo()\"") import '../b/y.dart';''',
    'metadata com parênteses aninhados': "@Foo(bar()) import '../b/y.dart';",
    'export com metadata e parênteses aninhados':
        "@Foo(bar()) export '../b/y.dart';",
  }.entries) {
    test('import novo (${form.key}) falha e allowlist libera', () {
      write('lib/modules/a/x.dart', '${form.value}\n');

      final blocked = run();
      expect(blocked.exitCode, 1);
      expect(blocked.stdout, contains(entry));

      allow([entry]);
      expect(run().exitCode, 0);
    });
  }

  test('ignora mesmo módulo, core, comentário e arquivo gerado', () {
    write(
      'lib/modules/a/x.dart',
      "// import '../b/y.dart';\n"
          "/*\nimport '../b/y.dart';\n*/\n"
          "import 'z.dart';\n"
          "import '../../core/c.dart';\n",
    );
    write('lib/modules/a/x.g.dart', "import '../b/y.dart';\n");
    write('lib/modules/a/x.freezed.dart', "import '../b/y.dart';\n");

    final r = run();
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
  });

  test('entrada obsoleta na allowlist falha', () {
    allow([entry]);

    final r = run();
    expect(r.exitCode, 1);
    expect(r.stdout, contains('entrada obsoleta'));
  });
}
