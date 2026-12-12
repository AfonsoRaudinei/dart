import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

/// `true` enquanto a story está em tela cheia, sem os botões.
///
/// A tela da story controla o valor; o `AppShell` o usa para esconder o
/// SmartButton só nessa rota.
final storyChromeHiddenProvider = StateProvider<bool>((ref) => false);

/// Ponto do case aberto em story. O mapa é recriado na volta e usa este ponto
/// para enquadrar o case em vez do GPS; consome e limpa o valor.
final storyReturnPointProvider = StateProvider<LatLng?>((ref) => null);

/// Case cujo sheet estava aberto antes da story. O mapa reabre o sheet na volta
/// e limpa o valor.
final storyReturnCaseIdProvider = StateProvider<String?>((ref) => null);
