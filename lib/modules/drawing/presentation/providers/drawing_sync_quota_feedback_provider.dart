import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Talhões omitidos no último sync de Desenho (ADR-066 fase 5). >0 dispara snackbar no mapa.
final drawingSyncQuotaOmittedProvider = StateProvider<int>((ref) => 0);

/// Pilhas duplicadas (mesmo nome + contorno) após load — snackbar no mapa, sem tombstone.
final drawingDuplicateStackNoticeProvider = StateProvider<String?>((ref) => null);