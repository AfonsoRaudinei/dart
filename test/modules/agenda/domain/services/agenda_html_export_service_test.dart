import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:soloforte_app/core/contracts/i_client_lookup.dart';
import 'package:soloforte_app/modules/agenda/domain/entities/event.dart';
import 'package:soloforte_app/modules/agenda/domain/enums/event_status.dart';
import 'package:soloforte_app/modules/agenda/domain/enums/event_type.dart';
import 'package:soloforte_app/modules/agenda/domain/services/agenda_html_export_service.dart';

String _between(String html, String start, String end) {
  final from = html.indexOf(start);
  expect(from, greaterThanOrEqualTo(0), reason: 'faltou $start');
  final to = html.indexOf(end, from + start.length);
  expect(to, greaterThan(from), reason: 'faltou $end');
  return html.substring(from, to);
}

class _DocumentsAt extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _DocumentsAt(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

Event _event() => Event(
  id: 'e1',
  tipo: EventType.visitaTecnica,
  clienteId: 'c1',
  titulo: 'Visita tecnica',
  dataInicioPlanejada: DateTime(2026, 7, 7, 8),
  dataFimPlanejada: DateTime(2026, 7, 7, 10),
  status: EventStatus.agendado,
  createdAt: DateTime(2026, 7, 1),
  updatedAt: DateTime(2026, 7, 1),
  syncStatus: 'pending',
);

Future<String> _header({String? logoPath, String? brandName}) async {
  final html = await AgendaHtmlExportService().export(
    events: [_event()],
    clientes: const {},
    oportunidades: const {},
    reportLogoPath: logoPath,
    reportBrandName: brandName,
  );
  return _between(html, '<div class="hdr">', '<div class="sum">');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late File logo;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('agenda_export_');
    logo = File('${dir.path}/logo.png')..writeAsBytesSync([1, 2, 3]);
    PathProviderPlatform.instance = _DocumentsAt(dir.path);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('timbre com logo e nome antes do título, com nome escapado', () async {
    final header = await _header(
      logoPath: logo.path,
      brandName: 'Silva & <Filhos>',
    );

    expect(header, contains('class="sf-issuer"'));
    expect(
      header,
      contains('<img class="sf-issuer-logo" src="data:image/png;base64,AQID"'),
    );
    expect(header, contains('Silva &amp; &lt;Filhos&gt;'));
    expect(
      header.indexOf('class="sf-issuer"'),
      lessThan(header.indexOf('class="hdr-title"')),
    );
  });

  test('só o nome: timbre sem imagem', () async {
    final header = await _header(brandName: 'Agro Silva');

    expect(header, contains('<span class="sf-issuer-name">Agro Silva</span>'));
    expect(header, isNot(contains('<img')));
  });

  test('só o logo: timbre sem nome', () async {
    final header = await _header(logoPath: logo.path);

    expect(header, contains('class="sf-issuer-logo"'));
    expect(header, isNot(contains('sf-issuer-name')));
  });

  test('CSS do timbre vai inline e deixa nome e logo legíveis', () async {
    final html = await AgendaHtmlExportService().export(
      events: [_event()],
      clientes: const {},
      oportunidades: const {},
      reportLogoPath: logo.path,
      reportBrandName: 'Agro Silva',
    );
    final css = _between(html, '<style>', '</style>');

    expect(
      css,
      contains(RegExp(r'\.sf-issuer-logo\{[^}]*background:#fff!important')),
    );
    expect(
      css,
      contains(RegExp(r'\.sf-issuer-name\{[^}]*color:#fff!important')),
    );
  });

  test('sem logo e sem nome o cabeçalho e o CSS ficam como antes', () async {
    final html = await AgendaHtmlExportService().export(
      events: [_event()],
      clientes: const {},
      oportunidades: const {},
      reportLogoPath: '${dir.path}/nao_existe.png',
      reportBrandName: '   ',
    );

    expect(
      _between(html, '<div class="hdr">', '<div class="sum">'),
      '<div class="hdr">\n'
      '  <div class="hdr-title">Agenda de Visitas</div>\n'
      '  <div class="hdr-meta"><b>1 eventos</b></div>\n'
      '</div>\n\n',
    );
    expect(html, isNot(contains('sf-issuer')));
  });

  test(
    'agenda exportada: marca só no rodapé, header sem slot de logo',
    () async {
      final event = Event(
        id: 'e1',
        tipo: EventType.visitaTecnica,
        clienteId: 'c1',
        titulo: 'Visita tecnica',
        dataInicioPlanejada: DateTime(2026, 7, 7, 8),
        dataFimPlanejada: DateTime(2026, 7, 7, 10),
        status: EventStatus.agendado,
        createdAt: DateTime(2026, 7, 1),
        updatedAt: DateTime(2026, 7, 1),
        syncStatus: 'pending',
        startTime: const TimeOfDay(hour: 8, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
      );

      final html = await AgendaHtmlExportService().export(
        events: [event],
        clientes: const {
          'c1': ClientSummary(id: 'c1', name: 'Cliente Teste', active: true),
        },
        oportunidades: const {},
        periodoLabel: 'Semana 28',
        consultantName: 'Agronomo Teste',
      );

      final header = _between(html, '<div class="hdr">', '<div class="sum">');
      expect(header, contains('Agenda de Visitas'));
      expect(header, isNot(contains('class="brand"')));
      expect(header, isNot(contains('<img')));
      expect(header, isNot(contains('SoloForte')));
      expect(header, isNot(contains(RegExp(r'<div[^>]*>\s*</div>'))));
      expect(html, isNot(contains('.brand{')));
      expect(html, isNot(contains('logo-img')));

      final footer = _between(html, '<div class="ftr">', '</body>');
      expect(
        footer,
        contains(RegExp(r'class="sf-footer-art" src="data:image/jpeg;base64,')),
      );
      expect(footer, contains('Baixe o SoloForte'));
      expect(footer, contains('sf-footer-qr'));
      expect(
        footer,
        contains('https://apps.apple.com/br/app/soloforte/id6759268985'),
      );
      expect(footer, isNot(contains('Agronomo Teste')));
      expect(footer, isNot(contains('Responsável')));
      expect(html, contains('Cliente Teste'));
    },
  );
}
