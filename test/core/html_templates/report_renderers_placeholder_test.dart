import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:soloforte_app/core/html_templates/combinado_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/marketing_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/ocorrencia_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/planejamento_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/propriedade_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/relatorio_html_renderer.dart';
import 'package:soloforte_app/core/html_templates/visita_html_renderer.dart';

import '../../support/path_provider_test_bindings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installPathProviderTestBindings();

  final now = DateTime.utc(2026, 6, 3, 12);

  Future<void> expectNoTemplateTokens(
    String type,
    Future<String> Function() render,
  ) async {
    final html = await render();
    expect(html, isNotEmpty, reason: type);
    expect(html, isNot(contains(RegExp(r'\{\{[^}]+\}\}'))), reason: type);
    expect(html, isNot(contains('fonts.googleapis.com')), reason: type);
  }

  test('rodape de marca e a arte azul com o link da App Store', () async {
    final branding = await RelatorioHtmlRenderer.brandingPlaceholders();
    final footer = branding['report_footer_signature']!;

    expect(
      footer,
      contains('href="https://apps.apple.com/br/app/soloforte/id6759268985"'),
    );
    expect(footer, contains('class="sf-footer-qr"'));
    // Sem QR Code e sem marca repetida à esquerda: só o link com o selo.
    expect(footer, isNot(contains('sf-footer-qr-img')));
    expect(footer, isNot(contains('<strong>SoloForte</strong>')));
    expect(footer, isNot(contains('class="sf-brand"')));
    // A arte já traz o logo e "Baixe o SoloForte": o texto fica no `alt`.
    expect(
      RegExp(
        r'<a class="sf-footer-qr" href="[^"]+"><img class="sf-footer-art" src="data:image/jpeg;base64,[^"]+" alt="Baixe o SoloForte na App Store e Google Play"',
      ).hasMatch(footer),
      isTrue,
    );
    expect(footer, isNot(contains('sf-brand-logo')));
  });

  test('faixa laranja fica antes do timbre, uma vez, sem entrar nele', () async {
    final html = await RelatorioHtmlRenderer.loadTemplate(
      'relatorio_combinado.html',
    );
    expect('class="sf-banner"'.allMatches(html).length, 1);
    final banner = html.indexOf('<div class="sf-banner">');
    final letterhead = html.indexOf('<header class="sf-letterhead">');
    expect(banner, greaterThan(-1));
    expect(banner, lessThan(letterhead));
    expect(
      html.substring(banner, letterhead),
      contains(
        RegExp(
          r'<img class="sf-banner-img" src="data:image/jpeg;base64,[^"]+" alt=""',
        ),
      ),
    );
    expect(
      _between(html, '<header class="sf-letterhead">', '</header>'),
      isNot(contains('<img')),
    );
  });

  test('renderers oficiais nao vazam placeholders handlebars', () async {
    await initializeDateFormatting('pt_BR');

    await expectNoTemplateTokens('planejamento semanal', () {
      final weekStart = DateTime.utc(2026, 7, 6);
      return PlanejamentoHtmlRenderer.render(
        weekStart: weekStart,
        weekEnd: weekStart.add(const Duration(days: 6)),
        days: [
          {
            'weekday_label': 'segunda-feira',
            'date_label': '6 jul 2026',
            'is_sunday': false,
            'events': [
              {
                'titulo': 'Visita tecnica',
                'horario': '08:00 – 10:00',
                'status': 'agendado',
                'status_label': 'Agendado',
                'cliente_nome': 'Cliente Teste',
                'fazenda_nome': 'Fazenda Norte',
                'tipo_label': 'Visita Técnica',
              },
            ],
          },
        ],
        totalEventos: 1,
        concluidos: 0,
        clientesUnicos: 1,
        consultantName: 'Agronomo Teste',
      );
    });

    await expectNoTemplateTokens('visita', () {
      return VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-1',
          'status': 'pendente_revisao',
          'title': 'Visita tecnica',
          'farmName': 'Fazenda Modelo',
          'periodStart': now.toIso8601String(),
          'periodEnd': now.add(const Duration(hours: 1)).toIso8601String(),
          'customNotes': 'Notas finais',
          'ocorrencias': [
            {
              'id': 'occ-1',
              'tipo': 'Insetos',
              'descricao': 'Lagarta em reboleira',
              'registradaEm': now.toIso8601String(),
            },
          ],
          'talhoes': [
            {
              'talhaoId': 'talhao-1',
              'nomeTalhao': 'Talhao Norte',
              'areaHectares': 12.4,
              'cultura': 'Soja',
              'safra': '2025/26',
            },
          ],
          'monitoramentos': [
            {
              'id': 'mon-1',
              'tipo': 'Fenologia',
              'dados': {'estadio': 'V4'},
              'coletadoEm': now.toIso8601String(),
            },
          ],
          'fotos': const <String>[],
          'publicacoesRefs': const ['pub-1'],
        },
        agronomistNome: 'Agronomo Teste',
        clienteNome: 'Cliente Teste',
        publicacoesTitulos: const {'pub-1': 'Manejo integrado'},
      );
    });

    await expectNoTemplateTokens('ocorrencia detalhada', () {
      return OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-1',
        'type': 'Media',
        'description': 'Insetos no baixeiro',
        'category': 'insetos',
        'status': 'draft',
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
        'sync_status': 'local',
        'lat': -10.1,
        'long': -48.2,
      });
    });

    await expectNoTemplateTokens('lista de ocorrencias', () {
      return OcorrenciaHtmlRenderer.renderLista(
        clienteNome: 'Cliente Teste',
        fazendaNome: 'Fazenda Modelo',
        talhaoNome: 'Talhao Norte',
        agronomistNome: 'Agronomo Teste',
        dataVisita: now,
        visitSessionId: 'sess-1',
        ocorrencias: [
          {
            'id': 'occ-1',
            'type': 'Media',
            'description': 'Insetos no baixeiro',
            'category': 'insetos',
            'status': 'draft',
            'created_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
            'sync_status': 'local',
          },
        ],
      );
    });

    await expectNoTemplateTokens('resumo propriedade', () {
      return PropriedadeHtmlRenderer.renderPropriedade(
        farmId: 'farm-1',
        farmNome: 'Fazenda Modelo',
        clienteNome: 'Cliente Teste',
        areaTotal: 200,
        municipio: 'Palmas',
        uf: 'TO',
        createdAt: now,
        updatedAt: now,
        fields: const [
          {
            'nome': 'Talhao Norte',
            'codigo': 'TN',
            'area_produtiva': 50.0,
            'centro_geo': '{}',
          },
        ],
      );
    });

    await expectNoTemplateTokens('historico visitas', () {
      return PropriedadeHtmlRenderer.renderHistorico(
        clienteNome: 'Cliente Teste',
        farmName: 'Fazenda Modelo',
        agronomistNomes: const {'agro-1': 'Agronomo Teste'},
        relatorios: [
          {
            'id': 'rel-1',
            'status': 'publicado',
            'title': 'Visita tecnica',
            'farm_name': 'Fazenda Modelo',
            'agronomist_id': 'agro-1',
            'period_start': now.toIso8601String(),
            'period_end': now.add(const Duration(hours: 1)).toIso8601String(),
            'ocorrencias': const [],
            'talhoes': const [],
            'fotos': const [],
            'publicacoes_refs': const [],
          },
        ],
      );
    });

    await expectNoTemplateTokens('marketing resultado', () {
      return MarketingHtmlRenderer.render(_marketingBase('resultado'));
    });

    await expectNoTemplateTokens('marketing antes/depois', () {
      return MarketingHtmlRenderer.render(_marketingBase('antes_depois'));
    });

    await expectNoTemplateTokens('marketing avaliacao', () {
      return MarketingHtmlRenderer.render({
        ..._marketingBase('avaliacao'),
        'nome_talhao': 'Talhao Norte',
        'tamanho_ha': 42.0,
        'conclusao_tecnica': 'Produto aprovado',
        'avaliacoes_json': jsonEncode([
          {
            'id': 'av-1',
            'titulo': 'Avaliação 1',
            'nome_lado_a': 'Testemunha',
            'nome_lado_b': 'Produto A',
            'cultura': 'Soja',
            'observacoes': 'Boa diferença visual.',
            'parametros': [
              {
                'id': 'p1',
                'titulo': 'Número de Grãos',
                'testemunha': 10,
                'teste': 12,
              },
            ],
          },
        ]),
      });
    });
  });

  test(
    'render visita: marca SoloForte só no rodapé, consultor só na assinatura',
    () async {
      await initializeDateFormatting('pt_BR');

      final html = await VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-brand',
          'status': 'publicado',
          'title': 'Visita branding',
          'farmName': 'Fazenda Branding',
          'periodStart': now.toIso8601String(),
          'periodEnd': now.add(const Duration(hours: 2)).toIso8601String(),
          'customNotes': '',
          'ocorrencias': const [],
          'talhoes': const [],
          'monitoramentos': const [],
          'fotos': const <String>[],
          'publicacoesRefs': const <String>[],
        },
        agronomistNome: 'Agronomo Teste',
        clienteNome: 'Cliente Teste',
        publicacoesTitulos: const {},
        reportBrandName: 'Agro Forte Consultoria',
        consultantRole: 'Consultoria',
      );

      expect(
        _between(html, '<header class="sf-letterhead">', '</header>'),
        contains(
          '<div class="sf-issuer">'
          '<span class="sf-issuer-name">Agro Forte Consultoria</span></div>',
        ),
      );
      expect('Agro Forte Consultoria'.allMatches(html).length, 1);
      expect(
        _between(html, '<footer class="sf-footer">', '</footer>'),
        isNot(contains('Agro Forte Consultoria')),
      );
      expect(html, contains('SoloForte'));
      expect(html, isNot(contains('logo-img')));
      expect(html, contains('sf-footer-art'));
      expect(html, isNot(contains('Responsável:')));
      expect(html, isNot(contains('sf-brand-tagline')));
      expect(
        RegExp('Agronomo Teste').allMatches(html).length,
        1,
        reason: 'consultor aparece só no bloco de assinatura',
      );
      expect(
        _between(html, '<div class="sf-signature">', '<footer'),
        contains('Agronomo Teste'),
      );
      expect(
        html,
        isNot(contains('Plataforma oficial de relatórios e exportação')),
      );
      expect(html, isNot(contains('footer-meta')));
      expect(html, isNot(contains('🌱')));
    },
  );

  test(
    'logo do usuario entra no timbre e o rodape SoloForte permanece',
    () async {
      await initializeDateFormatting('pt_BR');
      final dir = await Directory.systemTemp.createTemp('issuer_logo_');
      final logo = File('${dir.path}/logo.png');
      final image = img.Image(width: 128, height: 128);
      img.fill(image, color: img.ColorRgb8(20, 40, 160));
      await logo.writeAsBytes(img.encodePng(image));
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });

      final html = await VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-logo',
          'status': 'publicado',
          'title': 'Visita com logo',
          'farmName': 'Fazenda Logo',
          'periodStart': now.toIso8601String(),
          'periodEnd': now.add(const Duration(hours: 2)).toIso8601String(),
          'customNotes': '',
          'ocorrencias': const [],
          'talhoes': const [],
          'monitoramentos': const [],
          'fotos': const <String>[],
          'publicacoesRefs': const <String>[],
        },
        agronomistNome: 'Agronomo Teste',
        clienteNome: 'Cliente Teste',
        publicacoesTitulos: const {},
        reportLogoPath: logo.path,
        consultantRole: 'Consultoria',
      );

      final header = _between(
        html,
        '<header class="sf-letterhead">',
        '</header>',
      );
      expect(header, contains('class="sf-issuer-logo"'));
      expect(header, contains('data:image/png;base64,'));
      expect(header, isNot(contains('SoloForte')));
      final footer = _between(html, '<footer class="sf-footer">', '</footer>');
      expect(footer, contains('sf-footer-art'));
      expect(footer, contains('Baixe o SoloForte'));
    },
  );

  group('identidade do usuário no timbre', () {
    late Directory dir;
    late File logo;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('issuer_header_');
      logo = File('${dir.path}/logo.png');
      await logo.writeAsBytes(img.encodePng(img.Image(width: 8, height: 8)));
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<String> signature({String? name, String? logoPath}) async {
      final branding = await RelatorioHtmlRenderer.brandingPlaceholders(
        customBrandName: name,
        customLogoPath: logoPath,
      );
      return branding['report_header_signature']!;
    }

    test('logo com o nome ao lado, com escape HTML', () async {
      final html = await signature(
        name: '  Agro <Forte> & "Cia" ',
        logoPath: logo.path,
      );

      expect(html, startsWith('<div class="sf-issuer"><img'));
      expect(
        html,
        endsWith(
          '<span class="sf-issuer-name">'
          'Agro &lt;Forte&gt; &amp; &quot;Cia&quot;</span></div>',
        ),
      );
    });

    test('só o nome, só o logo ou nada', () async {
      final onlyName = await signature(name: 'Agro Forte');
      expect(onlyName, contains('sf-issuer-name'));
      expect(onlyName, isNot(contains('<img')));

      final onlyLogo = await signature(name: ' ', logoPath: logo.path);
      expect(onlyLogo, startsWith('<img class="sf-issuer-logo"'));
      expect(onlyLogo, isNot(contains('sf-issuer-name')));

      expect(await signature(), isEmpty);
    });

    test('todos os renderers com reportBrandName mostram o nome', () async {
      await initializeDateFormatting('pt_BR');
      const name = 'Agro Forte Consultoria';
      final documents = <String, String>{
        'ocorrencia': await OcorrenciaHtmlRenderer.renderDetalhe({
          'id': 'occ-name',
          'type': 'Alta',
          'category': 'insetos',
          'created_at': now.toIso8601String(),
        }, reportBrandName: name),
        'lista': await OcorrenciaHtmlRenderer.renderLista(
          clienteNome: 'Cliente',
          ocorrencias: const [],
          reportBrandName: name,
        ),
        'resumo': await PropriedadeHtmlRenderer.renderPropriedade(
          farmId: 'farm-1',
          farmNome: 'Fazenda',
          clienteNome: 'Cliente',
          areaTotal: 1,
          municipio: 'Palmas',
          uf: 'TO',
          createdAt: now,
          updatedAt: now,
          fields: const [],
          reportBrandName: name,
        ),
        'historico': await PropriedadeHtmlRenderer.renderHistorico(
          clienteNome: 'Cliente',
          farmName: 'Fazenda',
          agronomistNomes: const {},
          relatorios: const [],
          reportBrandName: name,
        ),
        'planejamento': await PlanejamentoHtmlRenderer.render(
          weekStart: now,
          weekEnd: now.add(const Duration(days: 6)),
          days: const [],
          totalEventos: 0,
          concluidos: 0,
          clientesUnicos: 0,
          reportBrandName: name,
        ),
        'combinado': await CombinadoHtmlRenderer.render(
          clienteNome: 'Cliente',
          chapters: const [],
          reportBrandName: name,
        ),
        'marketing': await MarketingHtmlRenderer.render({
          ..._marketingBase('resultado'),
          'report_brand_name': name,
        }),
      };

      for (final entry in documents.entries) {
        expect(
          _between(entry.value, '<header class="sf-letterhead">', '</header>'),
          contains('<span class="sf-issuer-name">$name</span>'),
          reason: entry.key,
        );
        expect(entry.value, contains('.sf-issuer-name'), reason: entry.key);
      }
    });
  });

  test(
    'ocorrencia detalhada: sem logo no timbre, localizacao inline, sem meta rodape',
    () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe(
        {
          'id': 'occ-brand',
          'type': 'Média',
          'description': 'Ervas no baixeiro',
          'category': 'daninhas',
          'status': 'draft',
          'created_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
          'sync_status': 'local',
          'lat': -10.1,
          'long': -48.2,
        },
        consultantName: 'perfil consultor',
        consultantRole: 'consultor',
      );

      expect(html, isNot(contains('logo-img')));
      expect(
        _between(html, '<header class="sf-letterhead">', '</header>'),
        isNot(contains('<img')),
      );
      expect(html, contains('SoloForte'));
      expect(html, contains('localizacao-inline'));
      expect(html, contains('class="sf-map-link"'));
      expect(html, contains('Ponto registrado no mapa'));
      expect(html, isNot(contains('localizacao-block')));
      expect(html, isNot(contains('footer-meta')));
      expect(html, isNot(contains('ID: OCC-BRAN')));
      expect(html, isNot(contains('Sync:')));
      expect(html, isNot(contains('⚠')));
      expect(html, isNot(contains('cat-emoji')));
    },
  );

  test('ocorrencia detalhada: fotos ampliáveis, sem emoji, só Criado em e '
      'cliente/fazenda/talhão só no header', () async {
    await initializeDateFormatting('pt_BR');

    final html = await OcorrenciaHtmlRenderer.renderDetalhe({
      'id': 'occ-lb',
      'type': 'Alta',
      'description': 'Lagarta no baixeiro',
      'category': 'insetos',
      'status': 'draft',
      'created_at': now.toIso8601String(),
      'updated_at': now.add(const Duration(days: 2)).toIso8601String(),
      'sync_status': 'local',
      'foto_base64': 'https://example.com/capa.jpg',
      'fotos_categorias_json': jsonEncode({
        'insetos': ['https://example.com/a.jpg', 'https://example.com/b.jpg'],
        'doenca': ['https://example.com/c.jpg'],
      }),
      'notas_categorias_json': jsonEncode({'insetos': 'Nota técnica'}),
      'metricas_json': jsonEncode({
        'insetos': {'severidade': 3},
      }),
      'cliente_nome': 'Produtor <Teste>',
      'fazenda_nome': 'Fazenda Norte',
      'talhao_nome': 'Talhão 7',
    });

    expect(html, isNot(contains(RegExp(r'\{\{[^}]+\}\}'))));

    expect(html, contains('id="sf-foto-hero" class="sf-lb-toggle"'));
    expect(html, contains('<label for="sf-foto-hero" class="photo-hero">'));
    expect(html, contains('Foto 1 · Insetos · 03/06/2026'));
    for (final n in [1, 2, 3]) {
      expect(
        RegExp('id="sf-foto-$n"').allMatches(html).length,
        1,
        reason: 'id sf-foto-$n deve ser único',
      );
      expect(html, contains('<label for="sf-foto-$n" class="galeria-foto">'));
      expect(html, contains('<figcaption>Foto ${n + 1}</figcaption>'));
    }
    expect(html, isNot(contains('id="sf-foto-4"')));
    expect(html, contains('.sf-lb-toggle:checked + label'));
    expect(html, isNot(contains('<div class="galeria-foto">')));

    for (final emoji in ['🐛', '🦠', '🌿', '🧪', '💧', '🪨', '🌾']) {
      expect(html, isNot(contains(emoji)), reason: emoji);
    }
    expect(html, isNot(contains('galeria-grupo-emoji')));
    expect(html, isNot(contains('nota-emoji')));

    expect(html, isNot(contains('Histórico')));
    expect(html, isNot(contains('Atualizado em')));
    expect(html, contains('sf-created-at">Criado em '));
    expect(
      html.indexOf('class="sf-created-at"'),
      lessThan(html.indexOf('<footer')),
    );

    expect(
      html,
      contains(
        'Produtor &lt;Teste&gt; · Fazenda Norte · Talhão 7 · 03/06/2026',
      ),
    );
    final ficha = _between(
      html,
      '<span class="sf-section-num"></span>Ficha técnica',
      '</section>',
    );
    expect(ficha, isNot(contains('>Cliente</span>')));
    expect(ficha, isNot(contains('>Fazenda</span>')));
    expect(ficha, isNot(contains('>Talhão</span>')));
    expect(RegExp('Produtor &lt;Teste&gt;').allMatches(html).length, 1);
    expect(RegExp('Fazenda Norte').allMatches(html).length, 1);
    expect(RegExp('Talhão 7').allMatches(html).length, 1);
  });

  test(
    'ocorrencia detalhada: legenda do usuário em figcaption e alt',
    () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-caption',
        'type': 'Alta',
        'description': 'Broto novos',
        'category': 'daninhas',
        'created_at': now.toIso8601String(),
        'foto_base64': 'https://example.com/capa.jpg',
        'photo_path': 'https://example.com/capa.jpg',
        'fotos_categorias_json': jsonEncode({
          'daninhas': [
            'https://example.com/capa.jpg',
            'https://example.com/a.jpg',
          ],
          '_captions': {
            'https://example.com/capa.jpg': 'Capa da infestação',
            'https://example.com/a.jpg': 'Folha <mancha>',
          },
        }),
      });

      expect(
        html,
        contains('Capa da infestação · Ervas Daninhas · 03/06/2026'),
      );
      expect(html, contains('<figcaption>Folha &lt;mancha&gt;</figcaption>'));
      expect(html, contains('alt="Folha &lt;mancha&gt;"'));
      expect(html, isNot(contains('<figcaption>Foto 2</figcaption>')));
    },
  );

  final emoji = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]',
    unicode: true,
  );

  void expectEditorialDocument(String html, {required String reason}) {
    expect(html, isNot(contains('fonts.googleapis.com')), reason: reason);
    expect(html, isNot(contains('{{sf_base_css}}')), reason: reason);
    expect(html, isNot(contains(RegExp(r'\{\{[^}]+\}\}'))), reason: reason);
    expect(html, contains('.sf-letterhead'), reason: reason);
    expect(html, contains('class="sf-letterhead"'), reason: reason);
    final letterhead = _between(
      html,
      '<header class="sf-letterhead">',
      '</header>',
    );
    expect(letterhead, isNot(contains('<img')), reason: reason);
    expect(letterhead, isNot(contains('SoloForte')), reason: reason);
    final footer = _between(html, '<footer class="sf-footer">', '</footer>');
    expect(
      footer,
      contains(RegExp(r'class="sf-footer-art" src="data:image/jpeg;base64,')),
      reason: reason,
    );
    expect(footer, contains('Baixe o SoloForte'), reason: reason);
    expect(footer, isNot(contains('Responsável')), reason: reason);
    expect(footer, isNot(contains('Agronomo Teste')), reason: reason);
    expect(html, isNot(contains('logo-img')), reason: reason);
    expect(html, isNot(contains('invert(1)')), reason: reason);
    expect(html, isNot(contains('radial-gradient')), reason: reason);
    expect(html, isNot(contains('section-label-bar')), reason: reason);
    expect(html, isNot(contains('text-transform: uppercase')), reason: reason);
    expect(html, isNot(contains(emoji)), reason: reason);
  }

  void expectNoLegacyChrome(String html, {required String reason}) {
    for (final legacy in [
      'class="pill',
      'tipo-badge',
      'kpi-card',
      'resumo-card',
      'status-badge',
      'counter-chip',
      'empty-state',
      'box-shadow: 0 1px 4px',
      'DM Serif Display',
      'sync_status',
      'Sync:',
    ]) {
      expect(html, isNot(contains(legacy)), reason: '$reason: $legacy');
    }
    expect(html, contains('class="sf-sheet'), reason: reason);
    expect(html, contains('class="sf-section-num"'), reason: reason);
    expect(html, contains('class="sf-footer"'), reason: reason);
    expect(html, contains('sf-footer-art'), reason: reason);
  }

  group('documento editorial (pilotos)', () {
    test(
      'ocorrencia detalhada usa base editorial sem rótulos técnicos',
      () async {
        await initializeDateFormatting('pt_BR');

        final html = await OcorrenciaHtmlRenderer.renderDetalhe(
          {
            'id': 'occ-editorial-1234',
            'type': 'Média',
            'description': 'Lagarta no baixeiro',
            'category': 'insetos',
            'status': 'draft',
            'created_at': now.toIso8601String(),
            'lat': -10.1,
            'long': -48.2,
            'recomendacoes': 'Aplicar inseticida biológico.',
            'nutrientes_json': jsonEncode(['N', 'K']),
            'cliente_nome': 'Cliente Teste',
          },
          consultantName: 'Agronomo Teste',
          consultantRole: 'Consultoria',
        );

        expectEditorialDocument(html, reason: 'ocorrencia');
        expect(html, contains('Relatório de ocorrência'));
        expect(RegExp('Urgência média').allMatches(html).length, 1);
        expect(
          _between(html, '<header class="sf-letterhead">', '</header>'),
          contains('Urgência média'),
        );
        expect(html, isNot(contains('>Urgência</span>')));
        expect(html, isNot(contains('Rascunho')));
        expect(html, isNot(contains('>Situação</span>')));
        expect(html, isNot(contains(RegExp(r'>\s*draft\s*<'))));
        expect(html, isNot(contains('#OCC-EDIT')));
        expect(html, isNot(contains('OCC-EDIT')));
        expect(html, contains('class="sf-map-link"'));
        expect(html, contains('Ponto registrado no mapa'));
        expect(html, contains('google.com/maps/search'));
        expect(html, isNot(contains('-10.1</span>')));
        final ficha = _between(
          html,
          '<span class="sf-section-num"></span>Ficha técnica',
          '</section>',
        );
        expect(ficha, isNot(contains('>Cliente</span>')));
        expect(
          _between(html, '<header class="sf-letterhead">', '</header>'),
          contains('Cliente Teste'),
        );
        expect(html, contains('<p class="sf-prose">N, K</p>'));
        expect(html, isNot(contains('nutriente-badge')));
        expect(html, contains('Ordem de aplicação'));
        expect(html, contains('>O que fazer</span>'));
        expect(html, contains('Aplicar inseticida biológico.'));
        expect(html, contains('sf-sheet sf-ordem'));
        expect(html, contains('class="sf-signature"'));
        expect(html, contains('Agronomo Teste'));
        expect(
          html.indexOf('class="sf-signature"'),
          lessThan(html.indexOf('<footer')),
        );
      },
    );

    test('ocorrencia confirmada mostra só a urgência, sem situação', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-conf',
        'type': 'Alta',
        'category': 'doenca',
        'status': 'confirmed',
        'created_at': now.toIso8601String(),
      });

      expect(html, isNot(contains('Confirmada')));
      expect(html, isNot(contains('>Situação</span>')));
      expect(RegExp('Urgência alta').allMatches(html).length, 1);
      expect(html, isNot(contains(RegExp(r'>\s*confirmed\s*<'))));
      expect(html, isNot(contains('class="sf-signature"')));
    });

    test('ocorrencia confirmada mostra andamento e responsável', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-andamento',
        'type': 'Alta',
        'category': 'doenca',
        'status': 'confirmed',
        'andamento': 'em_atendimento',
        'responsavel_nome': 'Maria',
        'created_at': now.toIso8601String(),
      });

      expect(
        html,
        contains(
          '<span class="sf-dot media"></span>Andamento Em atendimento · Maria',
        ),
      );
      expect(html, isNot(contains('andamento_label')));
    });

    test('ocorrencia rascunho não renderiza andamento vazio', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-draft',
        'type': 'Alta',
        'category': 'doenca',
        'status': 'draft',
        'andamento': 'em_atendimento',
        'created_at': now.toIso8601String(),
      });

      expect(html, isNot(contains('Andamento')));
      expect(html, isNot(contains('andamento_label')));
      expect(html, isNot(contains('<span class="sf-dot "></span>')));
      expect(RegExp('Urgência alta').allMatches(html).length, 1);
    });

    test(
      'ocorrencia de amostra mostra código, coletor, trâmite e laudo',
      () async {
        await initializeDateFormatting('pt_BR');

        final html = await OcorrenciaHtmlRenderer.renderDetalhe({
          'id': 'occ-amostra',
          'type': 'Média',
          'category': 'amostra_solo',
          'amostra_solo': 1,
          'status': 'confirmed',
          'amostra_codigo': 'AS-<14>',
          'amostra_coletor': 'Equipe campo',
          'amostra_tramite': 'laudo_pronto',
          'amostra_laudo_texto': 'pH 5,8',
          'created_at': now.toIso8601String(),
        });

        expect(html, contains('>Código da amostra</span>'));
        expect(html, contains('AS-&lt;14&gt;'));
        expect(html, contains('>Equipe campo</span>'));
        expect(html, contains('>Laudo pronto</span>'));
        expect(html, contains('>pH 5,8</span>'));
        expect(html, isNot(contains('{{')));
        expect(html, isNot(contains('amostra_')));
      },
    );

    test('amostra legada sem campos mostra trâmite Coletada', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-amostra-legada',
        'type': 'Média',
        'category': 'amostra_solo',
        'amostra_solo': 1,
        'status': 'draft',
        'created_at': now.toIso8601String(),
      });

      expect(html, contains('>Trâmite</span>'));
      expect(html, contains('>Coletada</span>'));
      expect(html, isNot(contains('>Código da amostra</span>')));
      expect(html, isNot(contains('>Resumo do laudo</span>')));
      expect(html, isNot(contains('{{')));
      expect(html, isNot(contains('amostra_')));
      expect(html, isNot(contains('<span class="sf-row-value"></span>')));
    });

    test(
      'ocorrencia sem amostra não deixa resto de markup de amostra',
      () async {
        await initializeDateFormatting('pt_BR');

        final html = await OcorrenciaHtmlRenderer.renderDetalhe({
          'id': 'occ-sem-amostra',
          'type': 'Alta',
          'category': 'doenca',
          'status': 'draft',
          'amostra_codigo': 'AS-IGNORADO',
          'amostra_tramite': 'laboratorio',
          'created_at': now.toIso8601String(),
        });

        expect(html, isNot(contains('AS-IGNORADO')));
        expect(html, isNot(contains('Trâmite')));
        expect(html, isNot(contains('{{')));
        expect(html, isNot(contains('amostra_')));
        expect(html, isNot(contains('<span class="sf-row-value"></span>')));
      },
    );

    test(
      'ordem de aplicação mostra as três linhas e esconde as vazias',
      () async {
        await initializeDateFormatting('pt_BR');

        final html = await OcorrenciaHtmlRenderer.renderDetalhe({
          'id': 'occ-ordem',
          'type': 'Alta',
          'category': 'insetos',
          'created_at': now.toIso8601String(),
          'recomendacao_acao': 'Inseticida biológico',
          'recomendacao_dose': '0,5 L/ha',
          'recomendacao_quando': 'V4 a V6',
          'recomendacoes': 'texto legado que não deve substituir os campos',
        });

        expect(html, contains('Ordem de aplicação'));
        expect(html, contains('>O que fazer</span>'));
        expect(html, contains('Inseticida biológico'));
        expect(html, contains('>Dose</span>'));
        expect(html, contains('0,5 L/ha'));
        expect(html, contains('>Quando</span>'));
        expect(html, contains('V4 a V6'));
        expect(html, isNot(contains('texto legado')));
        expect(html, contains('sf-sheet sf-ordem'));
        expect(html, isNot(contains('{{')));
      },
    );

    test('ordem de aplicação escapa HTML dos três campos', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-ordem-escape',
        'type': 'Alta',
        'category': 'insetos',
        'created_at': now.toIso8601String(),
        'recomendacao_acao': '<script>alert(1)</script>',
        'recomendacao_dose': '1 L & 2 kg',
        'recomendacao_quando': 'pH < 5',
      });

      expect(html, isNot(contains('<script>alert(1)</script>')));
      expect(html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(html, contains('1 L &amp; 2 kg'));
      expect(html, contains('pH &lt; 5'));
      expect(html, isNot(contains('{{')));
    });

    test('ocorrência antiga só com recomendacoes mostra o texto', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-ordem-legado',
        'type': 'Média',
        'category': 'insetos',
        'created_at': now.toIso8601String(),
        'recomendacoes': 'Monitorar <reboleira> & bordadura',
      });

      expect(html, contains('Ordem de aplicação'));
      expect(html, contains('>O que fazer</span>'));
      expect(html, contains('Monitorar &lt;reboleira&gt; &amp; bordadura'));
      expect(html, isNot(contains('>Dose</span>')));
      expect(html, isNot(contains('{{')));
    });

    test('relatorio visita usa base editorial e preserva dados', () async {
      await initializeDateFormatting('pt_BR');

      final html = await VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-editorial',
          'status': 'publicado',
          'title': 'Visita técnica',
          'farmName': 'Fazenda Modelo',
          'periodStart': now.toIso8601String(),
          'periodEnd': now.add(const Duration(hours: 1)).toIso8601String(),
          'customNotes': 'Notas finais',
          'ocorrencias': [
            {
              'id': 'occ-1',
              'tipo': 'Insetos',
              'descricao': 'Lagarta em reboleira',
              'severity': 'moderada',
              'recomendacoes': 'Monitorar em 7 dias',
              'lat': -10.1234,
              'lng': -48.5678,
              'registradaEm': now.toIso8601String(),
            },
          ],
          'talhoes': [
            {
              'talhaoId': 'talhao-1',
              'nomeTalhao': 'Talhao Norte',
              'areaHectares': 42.0,
              'cultura': 'Soja',
              'safra': '2025/26',
            },
          ],
          'monitoramentos': [
            {
              'id': 'mon-1',
              'tipo': 'Fenologia',
              'dados': {'estadio': 'V4', 'altura_cm': 38},
              'coletadoEm': now.toIso8601String(),
            },
          ],
          'fotos': const <String>[],
          'publicacoesRefs': const ['pub-1'],
        },
        agronomistNome: 'Agronomo Teste',
        clienteNome: 'Cliente Teste',
        publicacoesTitulos: const {'pub-1': 'Manejo integrado'},
        consultantRole: 'Consultoria',
      );

      expectEditorialDocument(html, reason: 'visita');
      expect(html, contains('Relatório de visita'));
      expect(html, contains('Visita técnica'));
      expect(html, contains('Fazenda Modelo · Cliente Teste · 03/06/2026'));
      expect(RegExp('Publicado').allMatches(html).length, 1);
      expect(html, isNot(contains('>Situação</span>')));
      expect(html, isNot(contains('>Agrônomo</span>')));
      expect(html, contains('Talhao Norte'));
      expect(html, contains('Cultura: Soja · Safra: 2025/26'));
      expect(html, contains('42,0 ha'));
      expect(html, contains('Lagarta em reboleira'));
      expect(html, contains('Ordem de aplicação'));
      expect(html, contains('>O que fazer</span>'));
      expect(html, contains('Monitorar em 7 dias'));
      expect(html, contains('Moderada'));
      expect(html, contains('Ponto registrado no mapa'));
      expect(html, isNot(contains('-10.1234')));
      expect(html, contains('Fenologia'));
      expect(html, contains('V4'));
      expect(html, isNot(contains('>estadio<')));
      expect(html, isNot(contains('>altura_cm<')));
      expect(html, contains('>Estádio<'));
      expect(html, contains('>Altura (cm)<'));
      expect(html, contains('>38<'));
      expect(html, contains('Manejo integrado'));
      expect(html, contains('Notas finais'));
      expect(html, contains('class="sf-signature"'));
      expect(html, isNot(contains('talhao-chip')));
      expect(html, isNot(contains('publicacao-badge')));
    });
  });

  group('documento editorial (consultoria/agenda)', () {
    test(
      'lista de ocorrências agrupa por categoria sem emoji nem #id',
      () async {
        await initializeDateFormatting('pt_BR');

        final html = await OcorrenciaHtmlRenderer.renderLista(
          clienteNome: 'Cliente Teste',
          fazendaNome: 'Fazenda Modelo',
          talhaoNome: 'Talhao Norte',
          cultivar: 'BRS 1010',
          agronomistNome: 'Agronomo Teste',
          consultantRole: 'Consultoria',
          dataVisita: now,
          visitSessionId: 'sess-abcdef12',
          ocorrencias: [
            {
              'id': 'occ-lista-0001',
              'type': 'Media',
              'description': 'Insetos no baixeiro',
              'category': 'insetos',
              'status': 'draft',
              'created_at': now.toIso8601String(),
              'sync_status': 'local',
              'foto_base64': 'https://example.com/lagarta.jpg',
              'lat': -10.1234,
              'long': -48.5678,
            },
            {
              'id': 'occ-lista-0002',
              'type': 'Alta',
              'description': 'Ferrugem nas folhas',
              'category': 'doenca',
              'created_at': now.toIso8601String(),
              'amostra_solo': 1,
            },
          ],
        );

        expectEditorialDocument(html, reason: 'lista');
        expectNoLegacyChrome(html, reason: 'lista');
        expect(html, contains('Lista de ocorrências'));
        expect(html, isNot(contains('Relatório de Visita')));
        expect(html, contains('<h1 class="sf-title">Cliente Teste</h1>'));
        expect(
          html,
          contains('Fazenda Modelo · Talhao Norte · BRS 1010 · 03/06/2026'),
        );
        expect(html, contains('>Cultivar</span>'));
        expect(html, isNot(contains('>Cliente</span>')));
        expect(html, isNot(contains('>Fazenda</span>')));
        expect(html, isNot(contains('>Talhão</span>')));
        expect(html, isNot(contains('>Agrônomo</span>')));
        expect(RegExp('Agronomo Teste').allMatches(html).length, 1);
        expect(html, contains('>Data da visita</span>'));
        expect(html, contains('class="sf-stats"'));
        expect(html, contains('>ocorrências</span>'));
        expect(html, contains('>amostra de solo</span>'));
        expect(html, contains('1 · 50%'));
        expect(html, contains('0 · 0%'));
        expect(html, contains('Insetos · 1'));
        expect(html, contains('Doença · 1'));
        expect(html, contains('Ocorrência 1'));
        expect(html, contains('Ocorrência 2'));
        expect(html, contains('<span class="sf-dot media"></span>Média'));
        expect(html, contains('<span class="sf-dot alta"></span>Alta'));
        expect(html, contains('Insetos no baixeiro'));
        expect(html, contains('Ferrugem nas folhas'));
        expect(html, contains('Ponto registrado no mapa'));
        expect(html, contains('Amostra de solo coletada'));
        expect(html, contains('Foto 1'));
        expect(html, contains('id="sf-lista-foto-1" class="sf-lb-toggle"'));
        expect(html, contains('<label for="sf-lista-foto-1"'));
        expect(html, isNot(contains('-10.1234')));
        expect(html, isNot(contains('#OCC')));
        expect(html, isNot(contains('OCC-LIST')));
        expect(html, isNot(contains('SESS-ABC')));
        expect(html, isNot(contains(RegExp(r'>\s*draft\s*<'))));
        expect(html, contains('class="sf-signature"'));
        expect(html, contains('Consultoria'));
      },
    );

    test('lista de ocorrências vazia mostra estado neutro', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderLista(
        clienteNome: 'Cliente Teste',
        ocorrencias: const [],
      );

      expectEditorialDocument(html, reason: 'lista vazia');
      expect(html, contains('Nenhuma ocorrência registrada nesta visita.'));
      expect(html, isNot(contains('Distribuição por urgência')));
      expect(html, isNot(contains('>Fazenda</span>')));
      expect(html, isNot(contains('class="sf-signature"')));
    });

    test('histórico de visitas sem ids crus, com status em texto', () async {
      await initializeDateFormatting('pt_BR');

      const agronomistId = '3f2b9c1e-8a7d-4e6f-9b0a-1c2d3e4f5a6b';
      final html = await PropriedadeHtmlRenderer.renderHistorico(
        clienteNome: 'Cliente Teste',
        farmName: 'Fazenda Modelo',
        agronomistNomes: const {agronomistId: agronomistId},
        consultantName: 'Agronomo Teste',
        consultantRole: 'Consultoria',
        relatorios: [
          {
            'id': 'rel-hist-0001',
            'status': 'publicado',
            'title': 'Visita técnica',
            'farm_name': 'Fazenda Modelo',
            'agronomist_id': agronomistId,
            'period_start': now.toIso8601String(),
            'period_end': now.add(const Duration(days: 1)).toIso8601String(),
            'ocorrencias': const ['a', 'b'],
            'talhoes': const ['t'],
            'fotos': const ['f1', 'f2', 'f3'],
            'publicacoes_refs': const ['p'],
            'custom_notes': 'Retornar após a chuva',
          },
          {
            'id': 'rel-hist-0002',
            'status': 'pendente_revisao',
            'title': '',
            'farm_name': 'Fazenda Sul',
            'agronomist_id': 'agro-2',
            'period_start': now.add(const Duration(days: 10)).toIso8601String(),
          },
        ],
      );

      expectEditorialDocument(html, reason: 'historico');
      expectNoLegacyChrome(html, reason: 'historico');
      expect(html, contains('Histórico de visitas'));
      expect(html, contains('<h1 class="sf-title">Cliente Teste</h1>'));
      expect(html, contains('Fazenda Modelo · 03/06/2026 – 13/06/2026'));
      expect(html, contains('>visitas</span>'));
      expect(html, contains('>publicada</span>'));
      expect(html, contains('>em revisão</span>'));
      expect(html, contains('Visita técnica'));
      expect(html, contains('<span class="sf-dot ok"></span>Publicado'));
      expect(html, contains('<span class="sf-dot media"></span>Em revisão'));
      expect(html, contains('03/06/2026 – 04/06/2026'));
      expect(
        html,
        contains('2 ocorrências · 1 talhão · 3 fotos · 1 publicação'),
      );
      expect(html, contains('Retornar após a chuva'));
      expect(html, contains('Fazenda Sul'));
      expect(html, contains('agro-2'));
      expect(html, isNot(contains(agronomistId)));
      expect(html, isNot(contains('pendente_revisao')));
      expect(html, contains('class="sf-signature"'));
      expect(html, contains('Agronomo Teste'));
    });

    test('resumo da propriedade em ficha e talhões sem UUID', () async {
      await initializeDateFormatting('pt_BR');

      const talhaoUuid = '9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d';
      final html = await PropriedadeHtmlRenderer.renderPropriedade(
        farmId: 'farm-uuid-1234',
        farmNome: 'Fazenda Modelo',
        clienteNome: 'Cliente Teste',
        areaTotal: 200,
        municipio: 'Palmas',
        uf: 'TO',
        createdAt: now,
        updatedAt: now.add(const Duration(days: 5)),
        consultantName: 'Agronomo Teste',
        fields: const [
          {
            'nome': 'Talhao Norte',
            'codigo': 'TN',
            'area_produtiva': 50.0,
            'centro_geo': '{}',
            'bordadura_geo': '{}',
          },
          {
            'nome': 'Talhao Sul',
            'codigo': talhaoUuid,
            'area_produtiva': 30.5,
            'cultura': 'Soja',
            'safra': '2025/26',
          },
        ],
      );

      expectEditorialDocument(html, reason: 'propriedade');
      expectNoLegacyChrome(html, reason: 'propriedade');
      expect(html, contains('Resumo da propriedade'));
      expect(html, contains('<h1 class="sf-title">Fazenda Modelo</h1>'));
      expect(html, contains('Cliente Teste · Palmas · TO'));
      expect(html, contains('200,0'));
      expect(html, contains('80,5'));
      expect(html, contains('>talhões</span>'));
      expect(html, contains('>Município</span>'));
      expect(html, contains('>Cadastrado em</span>'));
      expect(html, contains('03/06/2026'));
      expect(html, contains('08/06/2026'));
      expect(html, contains('Talhao Norte'));
      expect(html, contains('Código TN'));
      expect(html, contains('Ponto registrado no mapa'));
      expect(html, contains('Com bordadura'));
      expect(html, contains('50,0 ha'));
      expect(html, contains('Cultura: Soja · Safra: 2025/26'));
      expect(html, isNot(contains(talhaoUuid)));
      expect(html, isNot(contains('#TN')));
      expect(html, isNot(contains('FARM-UUI')));
      expect(html, contains('class="sf-signature"'));
    });

    test('planejamento semanal com status em texto e sem pills', () async {
      await initializeDateFormatting('pt_BR');

      final weekStart = DateTime.utc(2026, 7, 6);
      final html = await PlanejamentoHtmlRenderer.render(
        weekStart: weekStart,
        weekEnd: weekStart.add(const Duration(days: 6)),
        days: [
          {
            'weekday_label': 'segunda-feira',
            'date_label': '6 jul 2026',
            'is_sunday': false,
            'events': [
              {
                'titulo': 'Visita técnica',
                'horario': '08:00 – 10:00',
                'status': 'concluido',
                'status_label': 'Concluído',
                'cliente_nome': 'Cliente Teste',
                'fazenda_nome': '—',
                'tipo_label': 'Visita Técnica',
              },
              {
                'titulo': 'Coleta de solo',
                'status': 'emAndamento',
                'status_label': 'Em andamento',
                'cliente_nome': 'Cliente Dois',
                'fazenda_nome': 'Fazenda Norte',
                'tipo_label': 'Amostragem',
              },
            ],
          },
          {
            'weekday_label': 'domingo',
            'date_label': '12 jul 2026',
            'is_sunday': true,
            'events': const [],
          },
        ],
        totalEventos: 2,
        concluidos: 1,
        clientesUnicos: 2,
        consultantName: 'Agronomo Teste',
        consultantRole: 'Consultoria',
      );

      expectEditorialDocument(html, reason: 'planejamento');
      expectNoLegacyChrome(html, reason: 'planejamento');
      expect(html, contains('Planejamento semanal'));
      expect(html, contains(RegExp(r'Semana de 6 jul\.? – 12 jul\.? 2026')));
      expect(html, contains('<p class="sf-subtitle">2 eventos</p>'));
      expect(RegExp('Agronomo Teste').allMatches(html).length, 1);
      expect(html, contains('>50%</span>'));
      expect(html, contains('>de eficiência</span>'));
      expect(html, contains('Segunda-feira · 6 jul 2026 · 1 de 2 concluídos'));
      expect(html, contains('day-group sunday">Domingo · 12 jul 2026'));
      expect(html, contains('Nenhum evento agendado'));
      expect(html, contains('<span class="sf-dot ok"></span>Concluído'));
      expect(html, contains('<span class="sf-dot media"></span>Em andamento'));
      expect(html, contains('08:00 – 10:00'));
      expect(html, contains('Cliente: Cliente Teste · Tipo: Visita Técnica'));
      expect(
        html,
        contains(
          'Cliente: Cliente Dois · Fazenda: Fazenda Norte · Tipo: Amostragem',
        ),
      );
      expect(html, isNot(contains('Fazenda: —')));
      expect(html, isNot(contains('efficiency-badge')));
      expect(html, contains('Salvar PDF'));
      expect(html, contains('class="sf-signature"'));
    });
  });

  test('humanizeKey converte chaves técnicas em rótulos legíveis', () {
    expect(RelatorioHtmlRenderer.humanizeKey('estadio'), 'Estádio');
    expect(RelatorioHtmlRenderer.humanizeKey('altura_cm'), 'Altura (cm)');
    expect(
      RelatorioHtmlRenderer.humanizeKey('incidencia_pct'),
      'Incidência (%)',
    );
    expect(RelatorioHtmlRenderer.humanizeKey('area_ha'), 'Área (ha)');
    expect(
      RelatorioHtmlRenderer.humanizeKey('plantas_por_metro'),
      'Plantas por metro',
    );
    expect(RelatorioHtmlRenderer.humanizeKey('severidade'), 'Severidade');
  });

  test(
    'base CSS de impressão não força a lista agrupada inteira na página',
    () {
      final css = File(
        'assets/html_templates/_sf_document_base.css',
      ).readAsStringSync();
      final printBlock = css.substring(css.indexOf('@media print'));
      final avoidRule = RegExp(
        r'([^{}]+)\{[^}]*page-break-inside:\s*avoid',
      ).firstMatch(printBlock);
      expect(avoidRule, isNotNull);
      final selectors = avoidRule!.group(1)!;
      expect(selectors, isNot(contains('.sf-sheet')));
      for (final selector in [
        '.sf-row',
        '.sf-item',
        '.sf-figure',
        '.sf-callout',
        '.sf-signature',
      ]) {
        expect(selectors, contains(selector));
      }
    },
  );

  test(
    'ocorrencia detalhada oculta cards de cliente/fazenda/talhão vazios',
    () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-sem-local',
        'type': 'Baixa',
        'category': 'doenca',
        'created_at': now.toIso8601String(),
        'cliente_nome': '',
      });

      expect(html, isNot(contains('>Cliente</span>')));
      expect(html, isNot(contains('>Fazenda</span>')));
      expect(html, isNot(contains('>Talhão</span>')));
      expect(html, isNot(contains('>Categoria</span>')));
      expect(html, contains('class="sf-title">Doença</h1>'));
    },
  );

  group('data-sf-photo', () {
    List<int> photoIndices(String html) => RegExp(
      r'data-sf-photo="(\d+)"',
    ).allMatches(html).map((match) => int.parse(match.group(1)!)).toList();

    test('ocorrencia detalhada numera capa e galeria em sequência', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-idx',
        'type': 'Alta',
        'category': 'insetos',
        'created_at': now.toIso8601String(),
        'foto_base64': 'https://example.com/capa.jpg',
        'fotos_categorias_json': jsonEncode({
          'insetos': ['https://example.com/a.jpg', 'https://example.com/b.jpg'],
          'doenca': ['https://example.com/c.jpg'],
        }),
      });

      expect(photoIndices(html), [0, 1, 2, 3]);
      // O CSS de impressão usa img[data-sf-photo]; isso não é foto sem número.
      final markup = html
          .replaceAll(RegExp(r'<script[\s\S]*?</script>'), '')
          .replaceAll(RegExp(r'<style[\s\S]*?</style>'), '');
      expect(markup, isNot(contains(RegExp(r'data-sf-photo(?!=)'))));
      expect(
        html,
        contains('<img data-sf-photo="0" src="https://example.com/capa.jpg"'),
      );
      expect(html, isNot(contains('sf-brand-logo" data-sf-photo')));
    });

    test('visita numera miniaturas de ocorrência e fotos da visita', () async {
      await initializeDateFormatting('pt_BR');

      final html = await VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-idx',
          'status': 'publicado',
          'title': 'Visita',
          'farmName': 'Fazenda',
          'periodStart': now.toIso8601String(),
          'ocorrencias': [
            {
              'tipo': 'Insetos',
              'fotoPaths': [
                'https://example.com/o1.jpg',
                'https://example.com/o2.jpg',
              ],
            },
          ],
          'fotos': const [
            'https://example.com/v1.jpg',
            'https://example.com/v2.jpg',
          ],
        },
        agronomistNome: '',
        clienteNome: 'Cliente',
        publicacoesTitulos: const {},
      );

      expect(photoIndices(html), [0, 1, 2, 3]);
      expect(
        html.indexOf('data-sf-photo="0"'),
        lessThan(html.indexOf('https://example.com/o1.jpg')),
      );
      expect(
        html.indexOf('data-sf-photo="3"'),
        lessThan(html.indexOf('https://example.com/v2.jpg')),
      );
    });

    test('visita escapa campos da amostra de solo', () async {
      await initializeDateFormatting('pt_BR');

      final html = await VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-amostra',
          'status': 'publicado',
          'title': 'Visita',
          'farmName': 'Fazenda',
          'periodStart': now.toIso8601String(),
          'ocorrencias': [
            {
              'id': 'occ-amostra',
              'tipo': 'Amostra de solo',
              'categoria': 'amostra_solo',
              'amostraCodigo': 'AS-<14>',
              'amostraColetor': 'João <b>',
              'amostraTramite': 'laudo_pronto',
              'amostraLaudoTexto': 'pH < 5 & K alto',
              'registradaEm': now.toIso8601String(),
            },
          ],
        },
        agronomistNome: '',
        clienteNome: 'Cliente',
        publicacoesTitulos: const {},
      );

      expect(html, contains('AS-&lt;14&gt;'));
      expect(html, contains('João &lt;b&gt;'));
      expect(html, contains('pH &lt; 5 &amp; K alto'));
      expect(html, isNot(contains('<b>')));
      expect(html, isNot(contains('{{')));
    });

    test('visita com amostra legada sem campos não vaza tokens', () async {
      await initializeDateFormatting('pt_BR');

      final html = await VisitaHtmlRenderer.render(
        relatorio: {
          'id': 'rel-amostra-legada',
          'status': 'publicado',
          'title': 'Visita',
          'farmName': 'Fazenda',
          'periodStart': now.toIso8601String(),
          'ocorrencias': [
            {
              'id': 'occ-legada',
              'tipo': 'Amostra de solo',
              'categoria': 'amostra_solo',
              'registradaEm': now.toIso8601String(),
            },
          ],
        },
        agronomistNome: '',
        clienteNome: 'Cliente',
        publicacoesTitulos: const {},
      );

      expect(html, isNot(contains('{{')));
      expect(html, isNot(contains('amostra_')));
    });

    test('lista de ocorrências numera miniaturas', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderLista(
        clienteNome: 'Cliente',
        ocorrencias: [
          for (var i = 0; i < 3; i++)
            {
              'id': 'occ-$i',
              'type': 'Baixa',
              'category': 'insetos',
              'foto_base64': 'https://example.com/l$i.jpg',
            },
        ],
      );

      expect(photoIndices(html), [0, 1, 2]);
    });

    test('texto livre com marcador escapado não vira foto', () async {
      await initializeDateFormatting('pt_BR');

      final html = await OcorrenciaHtmlRenderer.renderDetalhe({
        'id': 'occ-xss',
        'type': 'Baixa',
        'category': 'insetos',
        'description': '<img data-sf-photo src="x">',
      });

      expect(photoIndices(html), isEmpty);
      expect(html, contains('&lt;img data-sf-photo'));
    });
  });
}

String _between(String html, String start, String end) {
  final from = html.indexOf(start);
  expect(from, greaterThanOrEqualTo(0), reason: 'faltou $start');
  final to = html.indexOf(end, from + start.length);
  expect(to, greaterThan(from), reason: 'faltou $end');
  return html.substring(from, to);
}

Map<String, dynamic> _marketingBase(String tipo) {
  return {
    'tipo': tipo,
    'produtor_fazenda': 'Cliente Teste - Fazenda Modelo',
    'produto_utilizado': 'Produto X',
    'localizacao_texto': 'Palmas, TO',
    'visibilidade': 'publico',
    'produtividade_valor': 72,
    'produtividade_unidade': 'sc/ha',
    'quantidade_produzida': 1800,
    'economia_gerada': 'R\$ 12.000',
    'roi_calculado': 2.5,
    'roi_investimento': 10000,
    'roi_retorno': 25000,
    'prod_sem_produto': 60,
    'prod_com_produto': 64,
    'unidade_produtividade': 'sc/ha',
    'custo_produto_por_ha': 90,
    'valor_grao': 110,
    'tamanho_ha': 12.5,
    'area_total': 900,
    'parametros_json': jsonEncode([
      {
        'id': 'param-1',
        'titulo': 'Número de Grãos',
        'testemunha': 10,
        'teste': 12,
        'unidade': 'grãos/vagem',
      },
      {
        'id': 'param-2',
        'titulo': 'Vagens por Planta',
        'testemunha': 38,
        'teste': 47,
        'unidade': 'vagens/planta',
      },
    ]),
    'ganho_produtividade': '+12%',
    'descricao': 'Resultado validado em campo.',
    'lat': -10.1,
    'lng': -48.2,
    'nome_vendedor': 'Vendedor Teste',
    'telefone_vendedor': '(63) 99999-0000',
    'data_case': '2026-07-11T00:00:00.000Z',
    'criado_em': '2026-06-03T12:00:00.000Z',
    'status': 'publicado',
  };
}
