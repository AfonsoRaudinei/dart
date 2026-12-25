import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Divisórias do documento de relatório: cabeçalho, entre seções, antes da
/// assinatura e entre assinatura e "Criado em".
void main() {
  final css = File(
    'assets/html_templates/_sf_document_base.css',
  ).readAsStringSync();

  test('divisórias são só azul', () {
    expect(css, contains('--sf-band-blue: #4AA8E8;'));
    // Precisa ser imagem: uma cor pintaria o fundo inteiro no `background`.
    expect(
      css,
      contains(
        '--sf-band: linear-gradient(var(--sf-band-blue), var(--sf-band-blue));',
      ),
    );
    expect(css, isNot(contains('--sf-band-orange')));
  });

  test('timbre: faixa laranja em imagem, filete laranja e título azul', () {
    expect(css, contains('--sf-brand-orange: #FD7300;'));
    expect(css, contains('--sf-brand-navy: #002F6C;'));
    final banner = RegExp(
      r'\.sf-banner-img\s*\{[^}]*\}',
    ).firstMatch(css)!.group(0)!;
    expect(banner, contains('width: 100%'));
    expect(banner, isNot(contains('border-radius')));
    final band = RegExp(r'\.sf-banner\s*\{[^}]*\}').firstMatch(css)!.group(0)!;
    // Borda a borda: anula o respiro de cima e dos lados do documento.
    expect(
      band,
      contains('calc(-1 * var(--sf-doc-pad-y)) calc(-1 * var(--sf-doc-pad-x))'),
    );
    // Na impressão o respiro é a margem da página: nada passa dela.
    expect(css, contains('--sf-doc-pad-x: 0px;'));
    expect(
      RegExp(
        r'\.sf-letterhead \.sf-title::before\s*\{[^}]*background:\s*var\(--sf-brand-orange\)',
      ).hasMatch(css),
      isTrue,
    );
    expect(
      RegExp(
        r'\.sf-title\s*\{[^}]*color:\s*var\(--sf-brand-navy\)',
      ).hasMatch(css),
      isTrue,
    );
    // O degradê do timbre vem da imagem, nunca de CSS.
    expect(css, isNot(contains('radial-gradient')));
  });

  test('seções, assinatura e data de criação têm divisória', () {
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

  test('rodapé é a arte azul de borda a borda, inteira na folha', () {
    final footer = RegExp(
      r'\.sf-footer\s*\{[^}]*\}',
    ).firstMatch(css)!.group(0)!;
    // Anula o respiro dos lados e de baixo do documento.
    expect(footer, contains('calc(-1 * var(--sf-doc-pad-x))'));
    expect(footer, contains('calc(-1 * var(--sf-doc-pad-y));'));
    expect(footer, contains('justify-content: center'));
    expect(footer, contains('break-inside: avoid'));
    final link = RegExp(
      r'\.sf-footer-qr\s*\{[^}]*\}',
    ).firstMatch(css)!.group(0)!;
    expect(link, isNot(contains('max-width')));
    final art = RegExp(
      r'\.sf-footer-art\s*\{[^}]*\}',
    ).firstMatch(css)!.group(0)!;
    expect(art, contains('width: 100%'));
    expect(css, isNot(contains('.sf-brand-copy')));
  });

  test('o CSS não carrega tags de documento (fragmentos dependem disso)', () {
    expect(css, isNot(contains('<main')));
    expect(css, isNot(contains('<header')));
  });
}
