import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:soloforte_app/modules/drawing/domain/models/drawing_models.dart';
import 'package:soloforte_app/ui/screens/map/campo_teste_case_handoff.dart';

DrawingFeature _teste() {
  final now = DateTime.utc(2026, 12, 29);
  return DrawingFeature(
    id: 'draw-1',
    geometry: DrawingPolygon(
      coordinates: const [
        [
          [-48.0, -10.0],
          [-49.0, -10.0],
          [-49.0, -11.0],
          [-48.0, -10.0],
        ],
      ],
    ),
    properties: DrawingProperties(
      nome: 'Teste Sheric',
      tipo: DrawingType.teste,
      origem: DrawingOrigin.desenho_manual,
      status: DrawingStatus.aprovado,
      autorId: 'u1',
      autorTipo: AuthorType.consultor,
      areaHa: 12.5,
      versao: 1,
      ativo: true,
      createdAt: now,
      updatedAt: now,
      syncStatus: SyncStatus.synced,
    ),
  );
}

void main() {
  testWidgets('desenho salvo para um case existente leva o editCaseId', (
    tester,
  ) async {
    late WidgetRef captured;
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            captured = ref;
            return const SizedBox();
          },
        ),
      ),
    );

    captured
        .read(campoTesteCaseResumeProvider.notifier)
        .state = const CampoTesteCaseResume(
      kind: CampoTesteCaseKind.avaliacao,
      fallbackPosition: LatLng(-10, -48),
      editCaseId: 'case-9',
    );
    queueCampoTesteCaseReopen(captured, _teste());

    final pedido = captured.read(campoTesteCaseOpenRequestProvider);
    expect(pedido, isNotNull);
    expect(pedido!.editCaseId, 'case-9');
    expect(pedido.seed.drawingId, 'draw-1');
    expect(captured.read(campoTesteCaseResumeProvider), isNull);
  });

  testWidgets('cadastro novo segue sem editCaseId', (tester) async {
    late WidgetRef captured;
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            captured = ref;
            return const SizedBox();
          },
        ),
      ),
    );

    captured
        .read(campoTesteCaseResumeProvider.notifier)
        .state = const CampoTesteCaseResume(
      kind: CampoTesteCaseKind.resultado,
      fallbackPosition: LatLng(-10, -48),
    );
    queueCampoTesteCaseReopen(captured, _teste());

    expect(
      captured.read(campoTesteCaseOpenRequestProvider)!.editCaseId,
      isNull,
    );
  });
}
