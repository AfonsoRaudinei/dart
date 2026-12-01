import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Talhões omitidos no último sync de Desenho (ADR-066 fase 5). >0 dispara snackbar no mapa.
final drawingSyncQuotaOmittedProvider = StateProvider<int>((ref) => 0);