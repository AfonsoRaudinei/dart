import '../../../components/map/map_sheet_state.dart';
import '../providers/map_armed_mode_provider.dart';

/// Condições para exibir a mão de toque longo (sem efeitos colaterais).
///
/// A mão fica no mapa livre. Some com sheet, modal, desenho ou modo armado.
bool mapLongPressHintEnvironmentReady({
  required bool mapReady,
  required ArmedMode armedMode,
  required MapSheetState? sheetState,
  required bool isModalOpen,
  required bool drawingSuppressesTaps,
}) {
  if (!mapReady) return false;
  if (armedMode != ArmedMode.none) return false;
  if (sheetState != null) return false;
  if (isModalOpen) return false;
  if (drawingSuppressesTaps) return false;
  return true;
}
