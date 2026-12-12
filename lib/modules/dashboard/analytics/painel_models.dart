import '../../../core/domain/map_models.dart';

/// Janela móvel do painel. Não é persistida.
const int kPainelWindowDays = 30;

class PainelWindow {
  const PainelWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  factory PainelWindow.ending(DateTime end) {
    return PainelWindow(
      start: end.subtract(const Duration(days: kPainelWindowDays)),
      end: end,
    );
  }

  bool contains(DateTime instant) {
    return !instant.isBefore(start) && !instant.isAfter(end);
  }
}

enum PestKind { doenca, insetos, daninhas }

enum DamageLevel { baixo, medio, alto }

class PestCount {
  const PestCount({
    required this.kind,
    required this.total,
    required this.baixo,
    required this.medio,
    required this.alto,
    required this.semNivel,
    required this.share,
  });

  final PestKind kind;
  final int total;
  final int baixo;
  final int medio;
  final int alto;
  final int semNivel;

  /// Fração em relação à categoria mais frequente. 1 quando é a maior.
  final double share;

  String get label => switch (kind) {
    PestKind.doenca => 'Doença',
    PestKind.insetos => 'Insetos',
    PestKind.daninhas => 'Ervas daninhas',
  };
}

class StageCount {
  const StageCount({required this.label, required this.total});

  final String label;
  final int total;
}

class VisitCount {
  const VisitCount({
    required this.label,
    required this.total,
    required this.emCampo,
    required this.encerradas,
  });

  final String label;
  final int total;
  final int emCampo;
  final int encerradas;
}

class FieldFocus {
  const FieldFocus({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

class FieldRow {
  const FieldRow({
    required this.id,
    required this.name,
    this.farmName,
    this.detail,
    this.focus,
  });

  final String id;
  final String name;
  final String? farmName;
  final String? detail;
  final FieldFocus? focus;
}

class BasemapRow {
  const BasemapRow({required this.layer, required this.label});

  final LayerType layer;
  final String label;
}

class PainelClientOption {
  const PainelClientOption({required this.id, required this.name});

  final String id;
  final String name;
}

/// Uma imagem NDVI. Não é série.
class FieldNdvi {
  const FieldNdvi({required this.imageDate, required this.ndviMean});

  final DateTime imageDate;
  final double ndviMean;
}

class FieldPestRow {
  const FieldPestRow({
    required this.fieldId,
    required this.name,
    required this.kind,
    required this.total,
    required this.baixo,
    required this.medio,
    required this.alto,
    required this.semNivel,
    required this.share,
    this.farmName,
    this.focus,
  });

  final String fieldId;
  final String name;
  final PestKind kind;
  final int total;
  final int baixo;
  final int medio;
  final int alto;
  final int semNivel;
  final double share;
  final String? farmName;
  final FieldFocus? focus;

  String get label => switch (kind) {
    PestKind.doenca => 'Doença',
    PestKind.insetos => 'Insetos',
    PestKind.daninhas => 'Ervas daninhas',
  };
}

class FieldEvolutionRow {
  const FieldEvolutionRow({
    required this.fieldId,
    required this.name,
    required this.stage,
    required this.at,
    this.farmName,
    this.ndviMean,
    this.ndviDate,
    this.focus,
  });

  final String fieldId;
  final String name;
  final String? farmName;
  final String stage;
  final DateTime at;
  final double? ndviMean;
  final DateTime? ndviDate;
  final FieldFocus? focus;
}

class VisitLine {
  const VisitLine({
    required this.id,
    required this.label,
    required this.start,
    required this.fieldName,
    required this.emCampo,
    this.end,
    this.focus,
  });

  final String id;
  final String label;
  final DateTime start;
  final DateTime? end;
  final String fieldName;
  final bool emCampo;
  final FieldFocus? focus;
}

/// Foto calculada na hora. Não é fonte de verdade.
class PainelSnapshot {
  const PainelSnapshot({
    required this.window,
    required this.pests,
    required this.stages,
    required this.visits,
    required this.visitsEmCampo,
    required this.visitsEncerradas,
    required this.comDano,
    required this.semVisita,
    required this.talhoes,
    required this.camadas,
    this.clientId,
    this.clientName,
    this.clients = const [],
    this.pestsByField = const [],
    this.evolution = const [],
    this.visitLines = const [],
    this.occurrenceError,
    this.fieldError,
    this.visitError,
  });

  final PainelWindow window;
  final String? clientId;
  final String? clientName;
  final List<PainelClientOption> clients;
  final List<PestCount> pests;
  final List<FieldPestRow> pestsByField;
  final List<StageCount> stages;
  final List<FieldEvolutionRow> evolution;
  final List<VisitCount> visits;
  final List<VisitLine> visitLines;
  final int visitsEmCampo;
  final int visitsEncerradas;
  final List<FieldRow> comDano;
  final List<FieldRow> semVisita;
  final int talhoes;
  final List<BasemapRow> camadas;
  final Object? occurrenceError;
  final Object? fieldError;
  final Object? visitError;

  bool get hasError =>
      occurrenceError != null || fieldError != null || visitError != null;
}
