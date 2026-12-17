import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/case_tipo.dart';
import '../../domain/enums/plano_marketing.dart';
import '../../domain/marketing_visibility_policy.dart';
import '../models/novo_case_comparacao.dart';

/// Prévia do pin enquanto o sheet de criar ou editar o case está aberto.
///
/// Sem `autoDispose`: o host do mapa observa este provider. A limpeza é
/// explícita ao fechar o sheet (REGRA-AUTODISPOSE-1).
final marketingCaseMapPreviewProvider = StateProvider<MarketingCaseMapPreview?>(
  (ref) => null,
);

class MarketingCaseMapPreview {
  final Object token;
  final double lat;
  final double lng;
  final PlanoMarketing? metal;
  final MarketingCase pinCase;
  final String? replaceCaseId;

  const MarketingCaseMapPreview({
    required this.token,
    required this.lat,
    required this.lng,
    required this.metal,
    required this.pinCase,
    this.replaceCaseId,
  });

  bool get semMetal => metal == null;
}

void publishMarketingCaseMapPreview(
  WidgetRef ref,
  MarketingCaseMapPreview preview,
) {
  ref.read(marketingCaseMapPreviewProvider.notifier).state = preview;
}

void clearMarketingCaseMapPreview(ProviderContainer container, Object token) {
  try {
    final current = container.read(marketingCaseMapPreviewProvider);
    if (current == null || current.token != token) return;
    container.read(marketingCaseMapPreviewProvider.notifier).state = null;
  } on StateError {
    // O container do teste (ou da árvore) já foi descartado no pós-frame.
  }
}

MarketingCaseMapPreview novoCaseMapPreview({
  required Object token,
  required double lat,
  required double lng,
  required CaseTipo tipo,
  required PlanoMarketing? metal,
  required String produto,
  required List<String> fotosResultado,
  NovoCaseComparacao? comparacao,
  String? fotoPinUrl,
}) {
  String? fotoAntes;
  String? fotoDepois;
  String? fotoPrincipal = fotosResultado.firstOrNull;
  if (comparacao != null) {
    final urls = [
      for (final slot in comparacao.fotos)
        if ((slot.url ?? '').trim().isNotEmpty) slot.url!.trim(),
    ];
    fotoAntes = urls.isNotEmpty ? urls.first : null;
    fotoDepois = urls.length > 1 ? urls[1] : null;
    fotoPrincipal = fotoPinUrl ?? fotoDepois ?? fotoAntes;
  }
  return MarketingCaseMapPreview(
    token: token,
    lat: lat,
    lng: lng,
    metal: metal,
    pinCase: marketingCaseMapPreviewPin(
      lat: lat,
      lng: lng,
      tipo: tipo,
      metal: metal,
      produtoUtilizado: produto,
      fotoPrincipalUrl: fotoPrincipal,
      fotoAntesUrl: fotoAntes,
      fotoDepoisUrl: fotoDepois,
    ),
  );
}

MarketingCaseMapPreview editCaseMapPreview({
  required Object token,
  required MarketingCase caso,
  required PlanoMarketing? metal,
  required String produto,
  required List<String> fotosResultado,
}) {
  return MarketingCaseMapPreview(
    token: token,
    lat: caso.lat,
    lng: caso.lng,
    metal: metal,
    replaceCaseId: caso.id,
    pinCase: marketingCaseMapPreviewPin(
      lat: caso.lat,
      lng: caso.lng,
      tipo: caso.tipo,
      metal: metal,
      produtoUtilizado: produto,
      fotoPrincipalUrl: fotosResultado.firstOrNull ?? caso.fotoPrincipalUrl,
      fotoAntesUrl: caso.fotoAntesUrl,
      fotoDepoisUrl: caso.fotoDepoisUrl,
      avaliacoesJson: caso.avaliacoesJson,
      original: caso,
    ),
  );
}

MarketingCase marketingCaseMapPreviewPin({
  required double lat,
  required double lng,
  required CaseTipo tipo,
  required PlanoMarketing? metal,
  required String produtoUtilizado,
  String? fotoPrincipalUrl,
  String? fotoAntesUrl,
  String? fotoDepoisUrl,
  String? avaliacoesJson,
  MarketingCase? original,
}) {
  final now = DateTime.now().toUtc();
  final visibilidade =
      metal ?? MarketingVisibilityPolicy.valorTecnicoSemSelecaoUi();
  if (original != null) {
    return original.copyWith(
      visibilidade: visibilidade,
      lat: lat,
      lng: lng,
      produtoUtilizado: produtoUtilizado,
      fotoPrincipalUrl: fotoPrincipalUrl,
      fotoAntesUrl: fotoAntesUrl,
      fotoDepoisUrl: fotoDepoisUrl,
      avaliacoesJson: avaliacoesJson,
      liberadoEm: metal == null ? null : (original.liberadoEm ?? now),
      clearLiberadoEm: metal == null,
    );
  }
  return MarketingCase(
    id: 'map-preview',
    tipo: tipo,
    visibilidade: visibilidade,
    lat: lat,
    lng: lng,
    localizacaoTexto: '',
    produtorFazenda: '',
    produtoUtilizado: produtoUtilizado,
    fotoPrincipalUrl: fotoPrincipalUrl,
    fotoAntesUrl: fotoAntesUrl,
    fotoDepoisUrl: fotoDepoisUrl,
    avaliacoesJson: avaliacoesJson,
    liberadoEm: metal == null ? null : now,
    criadoEm: now,
    atualizadoEm: now,
  );
}

/// Liga a prévia do mapa ao ciclo do sheet, sem gravar provider em
/// `initState` / `dispose` (REGRA-AUTODISPOSE-1).
mixin MarketingCaseMapPreviewBinding<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  final Object mapPreviewToken = Object();
  ProviderContainer? _mapPreviewContainer;

  MarketingCaseMapPreview? buildMapPreview();

  void bindMapPreview() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapPreviewContainer = ProviderScope.containerOf(context, listen: false);
      syncMapPreview();
    });
  }

  void syncMapPreview() {
    if (!mounted) return;
    final preview = buildMapPreview();
    if (preview == null) return;
    publishMarketingCaseMapPreview(ref, preview);
  }

  void unbindMapPreview() {
    final container = _mapPreviewContainer;
    final token = mapPreviewToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (container == null) return;
      clearMarketingCaseMapPreview(container, token);
    });
  }
}
