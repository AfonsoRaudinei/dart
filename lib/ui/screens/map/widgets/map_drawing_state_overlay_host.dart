import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/map_ui_providers.dart';
import '../../../../modules/drawing/domain/drawing_state.dart';
import '../../../../modules/drawing/presentation/providers/drawing_provider.dart';
import '../../../../modules/drawing/presentation/widgets/drawing_state_indicator.dart';
import '../../../components/map/map_sheet_state.dart';

/// Indicador de estado do desenho sobre o mapa.
///
/// [child] chega pronto do orquestrador: quando só o indicador muda, o Flutter
/// reaproveita a mesma instância e não reconstrói a árvore do mapa.
class MapDrawingStateOverlayHost extends ConsumerWidget {
  const MapDrawingStateOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (state, tool, holeCutActive) = ref.watch(
      drawingMapMetricsProvider.select(
        (m) => (m.state, m.tool, m.holeCutActive),
      ),
    );

    final holeCutBanner = holeCutActive && state == DrawingState.armed
        ? 'Desenhe o recorte dentro do talhão'
        : null;

    // Com o sheet "Salvar talhão" aberto, a faixa "Revisar e confirmar"
    // cobria o título: o próprio sheet já diz o que fazer.
    final reviewSheetOpen =
        state == DrawingState.reviewing &&
        ref.watch(
          mapSheetStateProvider.select((s) => s?.type == MapSheetType.draw),
        );

    return DrawingStateOverlay(
      state: reviewSheetOpen ? DrawingState.idle : state,
      tool: tool,
      message: holeCutBanner,
      child: child,
    );
  }
}
