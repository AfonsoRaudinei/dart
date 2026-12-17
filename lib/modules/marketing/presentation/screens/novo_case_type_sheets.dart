import 'package:flutter/material.dart';

import '../../../../core/contracts/i_active_visit_context_lookup.dart';
import '../../domain/entities/campo_teste_case_seed.dart';
import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/case_tipo.dart';
import 'novo_case_sheet.dart';

/// Wrappers tipados para abertura direta dos fluxos de marketing.
///
/// Mantem a montagem do [MarketingCase], validacoes, upload e persistencia no
/// [NovoCaseSheet] atual. Estes widgets apenas fixam o tipo inicial.
class NovoResultadoCaseSheet extends StatelessWidget {
  final double lat;
  final double lng;
  final ActiveVisitContext? initialVisitContext;
  final CampoTesteCaseSeed? campoTeste;
  final VoidCallback onClose;
  final void Function(MarketingCase) onPublicar;
  final bool compactHeader;
  final Widget? topAction;

  const NovoResultadoCaseSheet({
    super.key,
    required this.lat,
    required this.lng,
    this.initialVisitContext,
    this.campoTeste,
    required this.onClose,
    required this.onPublicar,
    this.compactHeader = false,
    this.topAction,
  });

  @override
  Widget build(BuildContext context) {
    return NovoCaseSheet(
      lat: lat,
      lng: lng,
      tipo: CaseTipo.resultado,
      initialVisitContext: initialVisitContext,
      campoTeste: campoTeste,
      onClose: onClose,
      onPublicar: onPublicar,
      compactHeader: compactHeader,
      topAction: topAction,
    );
  }
}

class NovoAntesDepoisCaseSheet extends StatelessWidget {
  final double lat;
  final double lng;
  final ActiveVisitContext? initialVisitContext;
  final CampoTesteCaseSeed? campoTeste;
  final VoidCallback onClose;
  final void Function(MarketingCase) onPublicar;
  final bool compactHeader;
  final Widget? topAction;

  const NovoAntesDepoisCaseSheet({
    super.key,
    required this.lat,
    required this.lng,
    this.initialVisitContext,
    this.campoTeste,
    required this.onClose,
    required this.onPublicar,
    this.compactHeader = false,
    this.topAction,
  });

  @override
  Widget build(BuildContext context) {
    return NovoCaseSheet(
      lat: lat,
      lng: lng,
      tipo: CaseTipo.antesDepois,
      initialVisitContext: initialVisitContext,
      campoTeste: campoTeste,
      onClose: onClose,
      onPublicar: onPublicar,
      compactHeader: compactHeader,
      topAction: topAction,
    );
  }
}

class NovaAvaliacaoCaseSheet extends StatelessWidget {
  final double lat;
  final double lng;
  final ActiveVisitContext? initialVisitContext;
  final VoidCallback onClose;
  final void Function(MarketingCase) onPublicar;
  final bool compactHeader;

  const NovaAvaliacaoCaseSheet({
    super.key,
    required this.lat,
    required this.lng,
    this.initialVisitContext,
    required this.onClose,
    required this.onPublicar,
    this.compactHeader = false,
  });

  @override
  Widget build(BuildContext context) {
    return NovoCaseSheet(
      lat: lat,
      lng: lng,
      tipo: CaseTipo.avaliacao,
      initialVisitContext: initialVisitContext,
      onClose: onClose,
      onPublicar: onPublicar,
      compactHeader: compactHeader,
    );
  }
}
