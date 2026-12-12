import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/contracts/i_producer_invite_writer.dart';
import 'package:soloforte_app/modules/consultoria/clients/presentation/widgets/producer_invite_dialog.dart';
import 'package:soloforte_app/modules/planos/domain/entities/user_plan.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_origem.dart';
import 'package:soloforte_app/modules/planos/domain/enums/plano_tipo.dart';
import 'package:soloforte_app/modules/planos/domain/plano_occurrence_share.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_identity.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_models.dart';
import 'package:soloforte_app/modules/produtor/data/producer_link_repository.dart';
import 'package:soloforte_app/modules/produtor/data/producer_linked_report.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('occurrence share Bronze+', () {
    test('createInvite barra ocorrência sem plano pago', () {
      final free = UserPlan.free(userId: 'u1');
      expect(
        () => ProducerLinkRepository.assertConsultorPodeCompartilharOcorrencias(
          free,
          const ProducerShareSelection(occurrences: true),
        ),
        throwsA(
          predicate(
            (e) =>
                e is Exception && e.toString().contains('Bronze ou superior'),
          ),
        ),
      );
    });

    test('RPC client_id é parseado', () {
      final ids = ProducerLinkRepository.clientIdsFromOccurrenceShareRpc([
        {'client_id': 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'},
        {'client_id': ''},
      ]);
      expect(ids, {'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee'});
    });

    test('plano bronze ativo libera flag de ocorrência', () {
      final paid = UserPlan(
        id: 'p1',
        userId: 'u1',
        plano: PlanoTipo.bronze,
        origem: PlanoOrigem.pagamento,
        ativo: true,
        iniciouEm: DateTime.utc(2026, 1, 1),
        expiraEm: DateTime.now().add(const Duration(days: 365)),
        criadoEm: DateTime.utc(2026, 1, 1),
      );
      expect(
        () => ProducerLinkRepository.assertConsultorPodeCompartilharOcorrencias(
          paid,
          const ProducerShareSelection(occurrences: true),
        ),
        returnsNormally,
      );
    });

    test('produtor free não pode ver ocorrências compartilhadas', () {
      final free = UserPlan.free(userId: 'produtor-1');
      expect(free.produtorPodeVerOcorrenciaCompartilhadaNoVinculo, isFalse);
      expect(
        () =>
            ProducerLinkRepository.assertProdutorPodeVerOcorrenciasCompartilhadas(
              free,
            ),
        throwsA(
          predicate(
            (e) =>
                e is Exception &&
                e.toString().contains('Ver ocorrências compartilhadas'),
          ),
        ),
      );
    });

    test('produtor bronze ativo pode ver', () {
      final paid = UserPlan(
        id: 'p2',
        userId: 'produtor-1',
        plano: PlanoTipo.bronze,
        origem: PlanoOrigem.pagamento,
        ativo: true,
        iniciouEm: DateTime.utc(2026, 1, 1),
        expiraEm: DateTime.now().add(const Duration(days: 365)),
        criadoEm: DateTime.utc(2026, 1, 1),
      );
      expect(paid.produtorPodeVerOcorrenciaCompartilhadaNoVinculo, isTrue);
      expect(
        () =>
            ProducerLinkRepository.assertProdutorPodeVerOcorrenciasCompartilhadas(
              paid,
            ),
        returnsNormally,
      );
    });
  });

  group('ProducerLinkRepository.createInvite error mapping', () {
    test('mapeia violação de RLS para orientação de sync/papel', () {
      final message = ProducerLinkRepository.mapCreateInviteError(
        const PostgrestException(
          message: 'new row violates row-level security policy',
          code: '42501',
        ),
      );

      expect(message, contains('sincronizado'));
      expect(message, contains('consultor'));
    });

    test('mapeia FK ausente para cliente não sincronizado', () {
      final message = ProducerLinkRepository.mapCreateInviteError(
        const PostgrestException(
          message: 'insert or update on table violates foreign key constraint',
          code: '23503',
        ),
      );

      expect(message, contains('Sincronizar'));
    });
  });

  group('ProducerLinkRepository token helpers', () {
    test('normaliza token removendo espaços e padronizando caixa', () {
      expect(
        ProducerLinkRepository.normalizeToken(' sf-abcd  - 1234 - ef56 '),
        'SF-ABCD-1234-EF56',
      );
    });

    test('extrai token da mensagem completa do WhatsApp', () {
      final message = ProducerInviteDialog.shareMessage(
        clientName: 'Jonathan',
        token: 'SF-ABCD-1234-EF56',
      );

      expect(
        ProducerLinkRepository.normalizeToken(message),
        'SF-ABCD-1234-EF56',
      );
    });

    test('texto sem código SF rejeita com orientação clara', () {
      expect(
        () => ProducerLinkRepository.normalizeToken('cole o token aqui'),
        throwsFormatException,
      );
    });

    test('hash é estável para variações de caixa e espaços', () {
      final a = ProducerLinkRepository.hashToken('SF-ABCD-1234-EF56');
      final b = ProducerLinkRepository.hashToken(' sf-abcd-1234-ef56 ');

      expect(a, b);
      expect(a, isNot(contains('ABCD')));
    });

    test('linha retornada pelo RPC pode vir em lista', () {
      final map = ProducerLinkRepository.linkRowFromRpc([
        {'id': 'link-1', 'status': 'active'},
      ]);

      expect(map, isNotNull);
      expect(map!['id'], 'link-1');
    });

    test('mapeia erro de papel produtor na aceitação', () {
      final message = ProducerLinkRepository.mapAcceptTokenError(
        const PostgrestException(
          message: 'producer_role_required',
          code: 'P0001',
        ),
      );

      expect(message, contains('produtor'));
    });

    test('receivedLinksOf descarta o convite do próprio dono', () {
      final owner = ProducerClientLink.fromRemote({
        'id': 'link-dono',
        'consultor_user_id': 'consultor-1',
        'client_id': 'client-1',
        'producer_user_id': 'consultor-1',
        'status': 'active',
        'expires_at': '2026-12-01T00:00:00.000Z',
        'used_at': '2026-11-02T00:00:00.000Z',
        'created_at': '2026-11-01T00:00:00.000Z',
        'updated_at': '2026-11-02T00:00:00.000Z',
      });
      final received = ProducerClientLink.fromRemote({
        'id': 'link-recebido',
        'consultor_user_id': 'outro-consultor',
        'client_id': 'client-2',
        'producer_user_id': 'consultor-1',
        'status': 'active',
        'expires_at': '2026-12-01T00:00:00.000Z',
        'used_at': '2026-11-02T00:00:00.000Z',
        'created_at': '2026-11-01T00:00:00.000Z',
        'updated_at': '2026-11-02T00:00:00.000Z',
      });
      final pending = ProducerClientLink.fromRemote({
        'id': 'link-pending',
        'consultor_user_id': 'outro-consultor',
        'client_id': 'client-3',
        'producer_user_id': 'consultor-1',
        'status': 'pending',
        'expires_at': '2026-12-01T00:00:00.000Z',
        'used_at': null,
        'created_at': '2026-11-01T00:00:00.000Z',
        'updated_at': '2026-11-01T00:00:00.000Z',
      });
      final otherProducer = ProducerClientLink.fromRemote({
        'id': 'link-outro',
        'consultor_user_id': 'outro-consultor',
        'client_id': 'client-4',
        'producer_user_id': 'produtor-2',
        'status': 'active',
        'expires_at': '2026-12-01T00:00:00.000Z',
        'used_at': '2026-11-02T00:00:00.000Z',
        'created_at': '2026-11-01T00:00:00.000Z',
        'updated_at': '2026-11-02T00:00:00.000Z',
      });

      final kept = ProducerLinkRepository.receivedLinksOf(
        userId: 'consultor-1',
        links: [owner, received, pending, otherProducer],
      );

      expect(kept, hasLength(1));
      expect(kept.single.id, 'link-recebido');
    });

    test('vínculo antigo sem colunas de escopo libera tudo', () {
      final link = ProducerClientLink.fromRemote({
        'id': 'link-1',
        'consultor_user_id': 'consultor-1',
        'client_id': 'client-1',
        'producer_user_id': 'produtor-1',
        'status': 'active',
        'expires_at': '2026-12-01T00:00:00.000Z',
        'used_at': null,
        'created_at': '2026-11-01T00:00:00.000Z',
        'updated_at': '2026-11-01T00:00:00.000Z',
      });

      expect(link.share.farms, isTrue);
      expect(link.share.fields, isTrue);
      expect(link.share.occurrences, isTrue);
      expect(link.share.reports, isTrue);
    });

    test('escopo falso no remoto permanece falso', () {
      final link = ProducerClientLink.fromRemote({
        'id': 'link-1',
        'consultor_user_id': 'consultor-1',
        'client_id': 'client-1',
        'producer_user_id': null,
        'status': 'pending',
        'expires_at': '2026-12-01T00:00:00.000Z',
        'used_at': null,
        'created_at': '2026-11-01T00:00:00.000Z',
        'updated_at': '2026-11-01T00:00:00.000Z',
        'share_farms': false,
        'share_fields': true,
        'share_occurrences': false,
        'share_reports': true,
      });

      expect(link.share.farms, isFalse);
      expect(link.share.fields, isTrue);
      expect(link.share.occurrences, isFalse);
      expect(link.share.reports, isTrue);
    });

    test('gera token no formato compartilhável', () {
      final token = ProducerLinkRepository.generateInviteToken(
        random: Random(7),
      );

      expect(
        token,
        matches(RegExp(r'^SF-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$')),
      );
    });
  });

  group('ocorrências vinculadas', () {
    test('select estreito só quando a coluna não existe no PostgREST', () {
      expect(
        ProducerLinkRepository.occurrenceSelectShouldRetryNarrow(
          const PostgrestException(
            message: 'Could not find the column',
            code: 'PGRST204',
          ),
        ),
        isTrue,
      );
      expect(
        ProducerLinkRepository.occurrenceSelectShouldRetryNarrow(
          const PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isFalse,
      );
    });

    test('select remoto não referencia colunas lat/long legadas', () {
      expect(
        ProducerLinkRepository.linkedOccurrenceColumns,
        isNot(contains('lat,')),
      );
      expect(
        ProducerLinkRepository.linkedOccurrenceColumns,
        contains('latitude'),
      );
      expect(
        ProducerLinkRepository.linkedOccurrenceColumns,
        contains('field_id'),
      );
    });

    test('occurrenceRowsFromRemote ignora linhas inválidas', () {
      final rows = ProducerLinkRepository.occurrenceRowsFromRemote([
        {
          'id': 'occ-1',
          'category': 'doenca',
          'description': 'Mancha foliar',
          'created_at': '2026-06-12T10:00:00.000Z',
          'deleted_at': null,
        },
        {
          'id': '',
          'category': 'doenca',
          'created_at': '2026-06-12T10:00:00.000Z',
        },
      ]);

      expect(rows, hasLength(1));
      expect(rows.first.id, 'occ-1');
      expect(rows.first.title, 'Mancha foliar');
    });
  });

  group('relatórios vinculados', () {
    test('usa relatorios_v2 como tabela remota do produtor', () {
      expect(ProducerLinkRepository.linkedReportsTable, 'relatorios_v2');
    });

    test('mapeia payload remoto de relatorios_v2', () {
      final report = ProducerLinkRepository.reportFromRemote({
        'id': 'report-1',
        'client_id': 'client-1',
        'titulo': 'Diagnóstico da safra',
        'created_at': '2026-06-12T10:00:00.000Z',
        'deleted_at': null,
      });

      expect(report.id, 'report-1');
      expect(report.title, 'Diagnóstico da safra');
      expect(report.farmName, 'Criado em 12/06/2026');
      expect(report.createdAt.toUtc(), DateTime.utc(2026, 6, 12, 10));
    });

    test('usa título técnico padrão quando titulo está vazio', () {
      final report = ProducerLinkRepository.reportFromRemote({
        'id': 'report-2',
        'client_id': 'client-1',
        'titulo': '   ',
        'created_at': '2026-06-12T10:00:00.000Z',
        'deleted_at': null,
      });

      expect(report.title, 'Relatório técnico');
    });

    test('ids vazios no relatório usam as ocorrências do vínculo', () {
      final report = ProducerLinkRepository.reportFromRemote({
        'id': 'report-3',
        'titulo': 'Visita',
        'created_at': '2026-06-12T10:00:00.000Z',
        'occurrence_ids': '[]',
      });
      final occurrences = [
        ProducerLinkedOccurrence(
          id: 'occ-1',
          title: 'Ferrugem',
          createdAt: DateTime.utc(2026, 6, 12),
        ),
      ];

      expect(report.occurrenceIds, isEmpty);
      expect(occurrencesForLinkedReport(report, occurrences), occurrences);
      expect(
        linkedOccurrenceReportRows(occurrences).single,
        containsPair('description', 'Ferrugem'),
      );
    });

    test('ids do relatório filtram a ocorrência do vínculo', () {
      final report = ProducerLinkRepository.reportFromRemote({
        'id': 'report-4',
        'titulo': 'Visita',
        'created_at': '2026-06-12T10:00:00.000Z',
        'occurrence_ids': '["occ-2"]',
      });
      final first = ProducerLinkedOccurrence(
        id: 'occ-1',
        title: 'Fora',
        createdAt: DateTime.utc(2026, 6, 12),
      );
      final second = ProducerLinkedOccurrence(
        id: 'occ-2',
        title: 'Dentro',
        createdAt: DateTime.utc(2026, 6, 12),
      );

      expect(
        occurrencesForLinkedReport(report, [first, second]).single.title,
        'Dentro',
      );
    });
  });

  test('offline mantém o vínculo e a fazenda salva do produtor', () {
    final now = DateTime.utc(2026, 6, 1);
    final link = ProducerClientLink(
      id: 'link-1',
      consultorUserId: 'consultor-1',
      clientId: 'produtor-1',
      producerUserId: 'produtor-1',
      status: 'active',
      expiresAt: now.add(const Duration(days: 7)),
      usedAt: now,
      createdAt: now,
      updatedAt: now,
    );

    final client = ProducerLinkRepository.linkedClientFromLocalRows(
      link: link,
      clientRow: {
        'id': 'produtor-1',
        'nome': 'Sítio Boa Vista',
        'telefone': '62999990000',
        'cidade': 'Rio Verde',
        'uf': 'GO',
      },
      farmRows: [
        {
          'id': 'farm-1',
          'nome': 'Fazenda Norte',
          'municipio': 'Rio Verde',
          'uf': 'GO',
          'area_total': 120.5,
        },
      ],
      fieldRows: [
        {
          'id': 'field-1',
          'fazenda_id': 'farm-1',
          'nome': 'Talhão A',
          'area_produtiva': 40,
          'bordadura_geo':
              '{"type":"Polygon","coordinates":[[[-48.0,-10.0],[-48.0,-10.1],[-47.9,-10.1],[-48.0,-10.0]]]}',
        },
      ],
    );

    expect(client.link.clientId, 'produtor-1');
    expect(client.name, 'Sítio Boa Vista');
    expect(client.farms, hasLength(1));
    expect(client.farms.single.name, 'Fazenda Norte');
    expect(client.farms.single.fields.single.name, 'Talhão A');
    expect(client.farms.single.fields.single.areaHa, 40);
    expect(client.farms.single.fields.single.hasGeometry, isTrue);
  });

  test('ocorrência remota usa a descrição e, sem ela, a categoria', () {
    final withDescription = ProducerLinkRepository.occurrenceFromRemote({
      'id': 'occ-1',
      'description': 'Ferrugem na bordadura',
      'category': 'doenca',
      'created_at': '2026-06-12T10:00:00.000Z',
      'latitude': -10.5,
      'longitude': -48.2,
    });

    expect(withDescription, isNotNull);
    expect(withDescription!.title, 'Ferrugem na bordadura');
    expect(withDescription.hasLocation, isTrue);

    final categoryOnly = ProducerLinkRepository.occurrenceTitle({
      'description': '   ',
      'category': 'area_visitada',
    });
    expect(categoryOnly, 'Área visitada');
  });

  test('leitura de vínculo ativo não corta pelo vencimento do token', () {
    final source = File(
      'lib/modules/produtor/data/producer_link_repository.dart',
    ).readAsStringSync();

    expect(source, isNot(contains(".gt('expires_at'")));
    expect(source, isNot(contains('expiresAt.toUtc().isAfter')));
    expect(source, contains("eq('status', 'active')"));
  });

  test('vínculo ativo antigo continua na leitura mesmo com token vencido', () {
    final expired = DateTime.utc(2020, 1, 1);
    final link = ProducerClientLink(
      id: 'link-old',
      consultorUserId: 'consultor-1',
      clientId: 'client-1',
      producerUserId: 'produtor-1',
      status: 'active',
      expiresAt: expired,
      usedAt: expired,
      createdAt: expired,
      updatedAt: expired,
    );

    final client = ProducerLinkRepository.linkedClientFromLocalRows(
      link: link,
      clientRow: {'nome': 'Jonathan'},
    );

    expect(client.link.status, 'active');
    expect(client.link.expiresAt.isBefore(DateTime.utc(2026, 1, 1)), isTrue);
  });

  test('pin Bronze do consultor exige consultor Bronze+ no vínculo', () {
    final when = DateTime.utc(2026, 11, 14);
    ProducerClientLink link(String consultorId) => ProducerClientLink(
      id: 'link-$consultorId',
      consultorUserId: consultorId,
      clientId: 'client-$consultorId',
      producerUserId: 'produtor-1',
      status: 'active',
      expiresAt: when,
      usedAt: when,
      createdAt: when,
      updatedAt: when,
    );

    expect(
      bronzePinClientIdsOf(
        [link('com-plano'), link('sem-plano')],
        const {'com-plano'},
      ),
      ['client-com-plano'],
    );
  });

  test('relatório do convite não exige a flag de ocorrência', () {
    final when = DateTime.utc(2026, 11, 14);
    ProducerClientLink link({required String id, required bool reports}) {
      return ProducerClientLink(
        id: id,
        consultorUserId: 'consultor-1',
        clientId: id,
        producerUserId: 'produtor-1',
        status: 'active',
        expiresAt: when,
        usedAt: when,
        createdAt: when,
        updatedAt: when,
        share: ProducerShareSelection(occurrences: false, reports: reports),
      );
    }

    expect(
      ProducerLinkRepository.reportClientIdsOf([
        link(id: 'com-relatorio', reports: true),
        link(id: 'sem-relatorio', reports: false),
      ]),
      ['com-relatorio'],
    );
  });

  group('identidade do vínculo', () {
    final when = DateTime.utc(2026, 12, 1);
    final link = ProducerClientLink(
      id: 'link-1',
      consultorUserId: 'dono',
      clientId: 'cliente-1',
      producerUserId: 'eu',
      status: 'active',
      expiresAt: when,
      usedAt: when,
      createdAt: when,
      updatedAt: when,
    );

    test('erro ao ler fazendas conserva o nome e quem compartilhou', () async {
      final farms = await ProducerLinkIdentity.readFarmsOrEmpty(
        () async => throw Exception('rede'),
      );
      final client = ProducerLinkIdentity.assembleLinkedClient(
        link: link,
        row: {
          'nome': 'João da Silva',
          'compartilhado_por': 'Maria',
          'documento': '123',
        },
        farms: farms,
      );

      expect(farms, isEmpty);
      expect(client.name, 'João da Silva');
      expect(client.sharedBy, 'Maria');
      expect(client.document, '123');
      expect(client.name, isNot(ProducerLinkIdentity.placeholderName));
    });

    test('remoto vazio com retrato em cache ainda mostra o nome', () {
      final cached = ProducerLinkIdentity.clientFromIdentityJson(
        link: link,
        json: ProducerLinkIdentity.identityJsonOf(
          ProducerLinkIdentity.assembleLinkedClient(
            link: link,
            row: {
              'nome': 'João da Silva',
              'telefone': '63 90000-0000',
              'compartilhado_por': 'Maria',
            },
          ),
        ),
      );
      final local = ProducerLinkRepository.linkedClientFromLocalRows(
        link: link,
      );
      final resolved = ProducerLinkIdentity.resolveLinkedClient(
        link: link,
        cached: cached,
        localFallback: local,
      );

      expect(local.name, ProducerLinkIdentity.placeholderName);
      expect(resolved?.name, 'João da Silva');
      expect(resolved?.sharedBy, 'Maria');
      expect(resolved?.phone, '63 90000-0000');
    });

    test('nome real do remoto não vira o placeholder', () {
      final remote = ProducerLinkIdentity.assembleLinkedClient(
        link: link,
        row: {'nome': 'João da Silva', 'compartilhado_por': 'Maria'},
      );
      final kept = ProducerLinkIdentity.applyKnownIdentity(
        remote,
        ProducerLinkRepository.linkedClientFromLocalRows(link: link),
      );

      expect(kept.name, 'João da Silva');
      expect(kept.sharedBy, 'Maria');
    });
  });
}
