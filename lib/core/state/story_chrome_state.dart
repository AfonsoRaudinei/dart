import 'package:flutter_riverpod/flutter_riverpod.dart';

/// `true` enquanto a story está em tela cheia, sem os botões.
///
/// A tela da story controla o valor; o `AppShell` o usa para esconder o
/// SmartButton só nessa rota.
final storyChromeHiddenProvider = StateProvider<bool>((ref) => false);
