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

  test('logo do rodapé é sólido, sem fundo, e o rodapé alinha à direita', () {
    expect(
      RegExp(r'\.sf-footer\s*\{[^}]*justify-content:\s*flex-end').hasMatch(css),
      isTrue,
    );
    final badge = RegExp(r'\.sf-footer-badge\s*\{[^}]*\}').firstMatch(css)!;
    expect(badge.group(0), isNot(contains('background')));
    expect(css, isNot(contains('.sf-brand-copy')));
  });

  test('o CSS não carrega tags de documento (fragmentos dependem disso)', () {
    expect(css, isNot(contains('<main')));
    expect(css, isNot(contains('<header')));
  });
}
