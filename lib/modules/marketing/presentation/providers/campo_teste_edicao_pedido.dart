import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/enums/case_tipo.dart';

/// Pedido do Editar case para desenhar o campo de teste de um case que já
/// existe. O host do mapa consome o pedido, arma o polígono de teste e, ao
/// salvar, vincula o desenho ao case ([caseId]) e reabre o Editar case.
class CampoTesteEdicaoPedido {
  const CampoTesteEdicaoPedido({
    required this.caseId,
    required this.tipo,
    required this.lat,
    required this.lng,
  });

  final String caseId;
  final CaseTipo tipo;

  /// Posição do pin do case: a câmera do mapa e o ponto de reserva do pedido.
  final double lat;
  final double lng;
}

final campoTesteEdicaoPedidoProvider = StateProvider<CampoTesteEdicaoPedido?>(
  (ref) => null,
);
