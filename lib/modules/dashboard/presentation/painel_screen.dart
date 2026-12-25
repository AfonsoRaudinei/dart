import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/layout_constants.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/user_facing_error.dart';
import '../../../ui/components/premium/premium_card.dart';
import '../../../ui/components/premium/premium_page_title.dart';
import '../../../ui/theme/premium/design_tokens.dart';
import '../analytics/painel_models.dart';
import '../analytics/painel_providers.dart';
import 'painel_evolution_section.dart';
import 'painel_intro.dart';

class PainelScreen extends ConsumerWidget {
  const PainelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final params = GoRouterState.of(context).uri.queryParameters;
    final raw = params['cliente'];
    final clientId = (raw == null || raw.isEmpty) ? null : raw;
    if (clientId == null && params['lista'] != '1') {
      return const PainelIntro();
    }
    final snapshot = ref.watch(painelSnapshotProvider(clientId));
    return Scaffold(
      backgroundColor: context.premiumBackground,
      body: SafeArea(
        child: snapshot.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, kFabSafeArea),
            children: [
              const PremiumPageTitle(
                'Resumo da lavoura',
                padding: EdgeInsets.fromLTRB(0, 12, 0, 12),
              ),
              PremiumEmptyCard(
                icon: Icons.cloud_off_outlined,
                title: 'Não deu para montar o painel',
                message: userFacingError(
                  error,
                  action: 'Não deu para ler os dados',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () =>
                    ref.invalidate(painelSnapshotProvider(clientId)),
                child: const Text('Tentar de novo'),
              ),
            ],
          ),
          data: (data) {
            if (clientId == null || data.clientId == null) {
              return _ClientPicker(
                snapshot: data,
                unknownId: clientId != null && data.clientId == null,
              );
            }
            return _PainelBody(snapshot: data, clientId: clientId);
          },
        ),
      ),
    );
  }
}

class _ClientPicker extends StatelessWidget {
  const _ClientPicker({required this.snapshot, required this.unknownId});

  final PainelSnapshot snapshot;
  final bool unknownId;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, kFabSafeArea),
      children: [
        const PremiumPageTitle(
          'Resumo da lavoura',
          padding: EdgeInsets.fromLTRB(0, 12, 0, 4),
        ),
        Text(
          'Escolha o cliente. O resumo mostra só a lavoura dele.',
          style: TextStyle(fontSize: 14, color: context.premiumTextSecondary),
        ),
        const SizedBox(height: 16),
        if (snapshot.occurrenceError != null)
          _ErrorLine(
            message: userFacingError(
              snapshot.occurrenceError,
              action: 'Não deu para ler os clientes',
            ),
          )
        else if (unknownId)
          const _EmptyLine(message: 'Esse cliente não está na lista.')
        else if (snapshot.clients.isEmpty)
          const _EmptyLine(
            message:
                'Nenhum cliente ativo. Cadastre um cliente para ver o painel.',
          )
        else
          for (final client in snapshot.clients)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PremiumCard(
                child: InkWell(
                  // push: o voltar do SmartButton retorna a esta lista.
                  onTap: () => context.push(
                    '${AppRoutes.painel}?cliente=${Uri.encodeQueryComponent(client.id)}',
                  ),
                  child: Text(
                    client.name,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: context.premiumTextPrimary,
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _PainelBody extends ConsumerWidget {
  const _PainelBody({required this.snapshot, required this.clientId});

  final PainelSnapshot snapshot;
  final String clientId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, kFabSafeArea),
      children: [
        const PremiumPageTitle(
          'Resumo da lavoura',
          padding: EdgeInsets.fromLTRB(0, 12, 0, 4),
        ),
        Text(
          '${snapshot.clientName ?? 'Cliente'}. Últimos $kPainelWindowDays dias. Só o que já está no cadastro.',
          style: TextStyle(fontSize: 14, color: context.premiumTextSecondary),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => context.go('${AppRoutes.painel}?lista=1'),
            child: const Text('Trocar cliente'),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            // push: o voltar do SmartButton retorna a este resumo.
            onPressed: () => context.push(
              '${AppRoutes.reports}?clienteId=${Uri.encodeQueryComponent(clientId)}',
            ),
            child: const Text('Ver relatórios deste cliente'),
          ),
        ),
        if (snapshot.hasError) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => ref.invalidate(painelSnapshotProvider(clientId)),
            child: const Text('Tentar de novo'),
          ),
        ],
        const SizedBox(height: 16),
        _Section(
          sectionKey: const Key('painel_pragas'),
          title: 'Pressão de pragas',
          child: _pests(context, snapshot),
        ),
        PainelEvolutionSection(clientId: clientId),
        _Section(
          sectionKey: const Key('painel_estadio'),
          title: 'Estádio da lavoura',
          child: _stages(snapshot),
        ),
        _Section(
          sectionKey: const Key('painel_visitas'),
          title: 'Suas visitas',
          child: _visits(context, snapshot),
        ),
        _Section(
          sectionKey: const Key('painel_camadas'),
          title: 'Camadas do mapa',
          child: _layers(context, snapshot),
        ),
        _Section(
          sectionKey: const Key('painel_dano'),
          title: 'Áreas com dano',
          child: _damage(snapshot),
        ),
        _Section(
          sectionKey: const Key('painel_sem_visita'),
          title: 'Áreas sem visita',
          child: _unvisited(snapshot),
        ),
      ],
    );
  }
}

Widget _pests(BuildContext context, PainelSnapshot snapshot) {
  if (snapshot.occurrenceError != null) {
    return _ErrorLine(
      message: userFacingError(
        snapshot.occurrenceError,
        action: 'Não deu para ler as ocorrências',
      ),
    );
  }
  if (snapshot.pestsByField.isEmpty) {
    return const _EmptyLine(
      message:
          'Nenhuma praga, doença ou daninha nestes $kPainelWindowDays dias.',
    );
  }
  final groups = <String, List<FieldPestRow>>{};
  for (final row in snapshot.pestsByField) {
    groups.putIfAbsent(row.fieldId, () => []).add(row);
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final entry in groups.entries) ...[
        Text(
          entry.value.first.name,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.premiumTextPrimary,
          ),
        ),
        if (entry.value.first.farmName != null)
          Text(
            entry.value.first.farmName!,
            style: TextStyle(fontSize: 12, color: context.premiumTextSecondary),
          ),
        for (final pest in entry.value)
          _CountBar(
            label: pest.label,
            total: pest.total,
            share: pest.share,
            detail: _fieldPestDetail(pest),
            onTap: pest.focus == null
                ? null
                : () => context.go(_focusUri(pest.focus!)),
          ),
        const SizedBox(height: 12),
      ],
    ],
  );
}

Widget _stages(PainelSnapshot snapshot) {
  if (snapshot.occurrenceError != null) {
    return _ErrorLine(
      message: userFacingError(
        snapshot.occurrenceError,
        action: 'Não deu para ler as ocorrências',
      ),
    );
  }
  if (snapshot.evolution.isEmpty) {
    return const _EmptyLine(
      message: 'Nenhum estádio registrado nas ocorrências deste período.',
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final row in snapshot.evolution) ...[
        Text(
          row.name,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        Text(row.stage),
        Text(_day(row.at)),
        if (row.ndviMean != null && row.ndviDate != null)
          Text(
            'NDVI ${row.ndviMean!.toStringAsFixed(2).replaceAll('.', ',')} em ${_day(row.ndviDate!)}',
          )
        else
          const Text('Sem imagem de NDVI neste talhão.'),
        const SizedBox(height: 10),
      ],
    ],
  );
}

Widget _visits(BuildContext context, PainelSnapshot snapshot) {
  if (snapshot.visitError != null) {
    return _ErrorLine(
      message: userFacingError(
        snapshot.visitError,
        action: 'Não deu para ler as visitas',
      ),
    );
  }
  if (snapshot.visitLines.isEmpty) {
    return const _EmptyLine(
      message:
          'Nenhuma visita neste período. Ela aparece aqui quando você entra no talhão.',
    );
  }
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${snapshot.visitsEmCampo} em campo · ${snapshot.visitsEncerradas} encerradas',
        style: TextStyle(fontSize: 13, color: context.premiumTextSecondary),
      ),
      const SizedBox(height: 8),
      for (final visit in snapshot.visitLines)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '${visit.label} · ${visit.fieldName} · ${_span(visit.start, visit.end)}',
          ),
        ),
    ],
  );
}

Widget _layers(BuildContext context, PainelSnapshot snapshot) {
  final talhoes = snapshot.fieldError == null
      ? '${snapshot.talhoes} talhões no mapa.'
      : null;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (talhoes != null) ...[
        Text(
          talhoes,
          style: TextStyle(fontSize: 13, color: context.premiumTextSecondary),
        ),
        const SizedBox(height: 8),
      ],
      for (final layer in snapshot.camadas)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            layer.label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: context.premiumTextPrimary,
            ),
          ),
        ),
      const SizedBox(height: 4),
      Text(
        'Para trocar a camada, use o botão no mapa.',
        style: TextStyle(fontSize: 13, color: context.premiumTextSecondary),
      ),
    ],
  );
}

Widget _damage(PainelSnapshot snapshot) {
  final error = snapshot.occurrenceError ?? snapshot.fieldError;
  if (error != null) {
    return _ErrorLine(
      message: userFacingError(
        error,
        action: snapshot.occurrenceError != null
            ? 'Não deu para ler as ocorrências'
            : 'Não deu para ler os talhões',
      ),
    );
  }
  if (snapshot.comDano.isEmpty) {
    return const _EmptyLine(
      message: 'Nenhuma área com nível de dano registrado.',
    );
  }
  return _FieldList(rows: snapshot.comDano);
}

Widget _unvisited(PainelSnapshot snapshot) {
  if (snapshot.fieldError != null) {
    return _ErrorLine(
      message: userFacingError(
        snapshot.fieldError,
        action: 'Não deu para ler os talhões',
      ),
    );
  }
  if (snapshot.visitError != null) {
    return _ErrorLine(
      message: userFacingError(
        snapshot.visitError,
        action: 'Não deu para ler as visitas',
      ),
    );
  }
  if (snapshot.talhoes == 0) {
    return const _EmptyLine(
      message: 'Nenhum talhão cadastrado. Desenhe o talhão para ver a lista.',
    );
  }
  if (snapshot.semVisita.isEmpty) {
    return const _EmptyLine(
      message: 'Todos os talhões tiveram visita neste período.',
    );
  }
  return _FieldList(rows: snapshot.semVisita);
}

class _FieldList extends StatelessWidget {
  const _FieldList({required this.rows});

  final List<FieldRow> rows;

  static const _limit = 20;

  @override
  Widget build(BuildContext context) {
    final visible = rows.take(_limit).toList();
    final hidden = rows.length - visible.length;
    return Column(
      children: [
        for (final row in visible) _FieldTile(row: row),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'E mais $hidden talhões.',
              style: TextStyle(
                fontSize: 13,
                color: context.premiumTextSecondary,
              ),
            ),
          ),
      ],
    );
  }
}

class _FieldTile extends StatelessWidget {
  const _FieldTile({required this.row});

  final FieldRow row;

  @override
  Widget build(BuildContext context) {
    final farm = row.farmName;
    final subtitle = [
      if (farm != null) farm,
      if (row.detail != null) row.detail!,
    ].join(' · ');
    final focus = row.focus;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.premiumTextPrimary,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.premiumTextSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (focus != null)
            TextButton(
              onPressed: () => context.go(_focusUri(focus)),
              child: const Text('Ver no mapa'),
            ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.sectionKey,
    required this.title,
    required this.child,
  });

  final Key sectionKey;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: sectionKey,
      padding: const EdgeInsets.only(bottom: 12),
      child: PremiumCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: context.premiumTextPrimary,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

class _CountBar extends StatelessWidget {
  const _CountBar({
    required this.label,
    required this.total,
    required this.share,
    this.detail,
    this.onTap,
  });

  final String label;
  final int total;
  final double share;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final width = share.clamp(0.08, 1.0);
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.premiumTextPrimary,
                ),
              ),
            ),
            Text(
              '$total',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: context.premiumTextPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: width,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(4),
              ),
              child: const SizedBox(height: 8),
            ),
          ),
        ),
        if (detail != null) ...[
          const SizedBox(height: 4),
          Text(
            detail!,
            style: TextStyle(fontSize: 12, color: context.premiumTextSecondary),
          ),
        ],
      ],
    );
    if (onTap == null) return column;
    return InkWell(onTap: onTap, child: column);
  }
}

String _focusUri(FieldFocus focus) {
  return '${AppRoutes.map}?modo=foco&lat=${focus.lat.toStringAsFixed(6)}'
      '&lng=${focus.lng.toStringAsFixed(6)}';
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: TextStyle(
        fontSize: 14,
        height: 1.35,
        color: context.premiumTextSecondary,
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: TextStyle(
        fontSize: 14,
        height: 1.35,
        color: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

String _day(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day/$month';
}

String _span(DateTime start, DateTime? end) {
  final from = _day(start);
  if (end == null) return from;
  final to = _day(end);
  if (to == from) return from;
  return '$from–$to';
}

String? _fieldPestDetail(FieldPestRow pest) {
  final parts = <String>[
    if (pest.alto > 0) '${pest.alto} alto',
    if (pest.medio > 0) '${pest.medio} médio',
    if (pest.baixo > 0) '${pest.baixo} baixo',
    if (pest.semNivel > 0) '${pest.semNivel} sem nível',
  ];
  if (parts.isEmpty) return null;
  return parts.join(' · ');
}
