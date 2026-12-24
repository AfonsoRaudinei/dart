import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Divisórias do documento de relatório: cabeçalho, entre seções, antes da
/// assinatura e entre assinatura e "Criado em".
void main() {
  final css = File(
    'assets/html_templates/_sf_document_base.css',
  ).readAsStringSync();

  test('divisórias são só azul, incluindo a faixa do topo', () {
    expect(css, contains('--sf-band-blue: #4AA8E8;'));
    // Precisa ser imagem: uma cor pintaria o fundo inteiro no `background`.
    expect(
      css,
      contains(
        '--sf-band: linear-gradient(var(--sf-band-blue), var(--sf-band-blue));',
      ),
    );
    expect(css, isNot(contains('--sf-band-orange')));
    expect(
      RegExp(
        r'\.sf-letterhead::before\s*\{[^}]*background:\s*var\(--sf-band-blue\)',
      ).hasMatch(css),
      isTrue,
    );
  });

  test('cabeçalho, seções, assinatura e data de criação têm divisória', () {
    expect(
      RegExp(
        r'\.sf-letterhead\s*\{[^}]*background:\s*var\(--sf-band\)',
      ).hasMatch(css),
      isTrue,
    );
    expect(
      RegExp(
        r'main > \.sf-section \+ \.sf-section\s*\{[^}]*background:\s*var\(--sf-band\)',
      ).hasMatch(css),
      isTrue,
    );
    expect(
      RegExp(
        r'\.sf-signature\s*\{[^}]*background:\s*var\(--sf-band\)',
      ).hasMatch(css),
      isTrue,
    );
    expect(
      RegExp(
        r'\.sf-signature \+ \.sf-created-at\s*\{[^}]*background:\s*var\(--sf-band\)',
      ).hasMatch(css),
      isTrue,
    );
  });

  test('rodapé é uma faixa azul de borda a borda com texto branco', () {
    final footer = RegExp(r'\.sf-footer\s*\{[^}]*\}').firstMatch(css)!.group(0)!;
    expect(
      footer,
      contains(
        'linear-gradient(90deg, var(--sf-band-blue) 0%, var(--sf-band-deep) 100%)',
      ),
    );
    expect(css, contains('--sf-band-deep: #2C5564;'));
    expect(footer, contains('justify-content: flex-end'));
    // Anula o respiro lateral e o de baixo do documento (faixa sem bordas brancas).
    expect(footer, contains('calc(-1 * var(--sf-doc-pad-x))'));
    expect(footer, contains('calc(-1 * var(--sf-doc-pad-y))'));
    final link = RegExp(r'\.sf-footer-qr\s*\{[^}]*\}').firstMatch(css)!.group(0)!;
    expect(link, contains('color: #fff'));
    expect(css, isNot(contains('.sf-brand-copy')));
  });

  test('o CSS não carrega tags de documento (fragmentos dependem disso)', () {
    expect(css, isNot(contains('<main')));
    expect(css, isNot(contains('<header')));
  });
}
