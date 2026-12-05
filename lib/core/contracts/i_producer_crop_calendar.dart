/// Plantio de um talhão do mapa, no calendário do produtor. ADR-062.
class ProducerCropPlanting {
  const ProducerCropPlanting({
    required this.fieldId,
    required this.fieldName,
    required this.farmId,
    required this.farmName,
    required this.material,
    required this.cultura,
    required this.safra,
    required this.dataPlantio,
    required this.dataEmergencia,
    required this.cicloDias,
    required this.canEdit,
    bool? plantioEditable,
    bool? cicloEditable,
    bool? cultivarEditable,
    this.informedByProducer = false,
  }) : plantioEditable = plantioEditable ?? canEdit,
       cicloEditable = cicloEditable ?? canEdit,
       cultivarEditable = cultivarEditable ?? canEdit;

  final String fieldId;
  final String fieldName;

  /// `fazenda_id` do talhão no mapa.
  final String? farmId;
  final String farmName;

  /// Cultivar (`drawings.material`).
  final String? material;
  final String? cultura;
  final String? safra;

  /// `yyyy-MM-dd`.
  final String? dataPlantio;

  /// `yyyy-MM-dd`.
  final String? dataEmergencia;
  final int? cicloDias;

  /// Talhão da propriedade própria.
  final bool canEdit;

  /// No talhão do consultor, o produtor preenche só o que veio vazio.
  final bool plantioEditable;
  final bool cicloEditable;
  final bool cultivarEditable;

  /// Algum valor exibido veio do registro do produtor. ADR-074.
  final bool informedByProducer;

  ProducerCropPlanting withFarmName(String name) => ProducerCropPlanting(
    fieldId: fieldId,
    fieldName: fieldName,
    farmId: farmId,
    farmName: name,
    material: material,
    cultura: cultura,
    safra: safra,
    dataPlantio: dataPlantio,
    dataEmergencia: dataEmergencia,
    cicloDias: cicloDias,
    canEdit: canEdit,
    plantioEditable: plantioEditable,
    cicloEditable: cicloEditable,
    cultivarEditable: cultivarEditable,
    informedByProducer: informedByProducer,
  );
}

/// Calendário de plantio do produtor. Lê o talhão do mapa (`drawings`).
/// ADR-062.
abstract interface class IProducerCropCalendar {
  Future<List<ProducerCropPlanting>> listForProducer();

  /// Grava plantio, cultivar e ciclo.
  ///
  /// Talhão próprio grava no desenho. Talhão do consultor grava no registro do
  /// produtor, sem tocar no desenho, e só nos campos que o consultor deixou
  /// vazios; campo preenchido por ele lança [StateError]. ADR-074.
  ///
  /// Null mantém o valor atual. String vazia limpa. [cicloDias] aceita dígitos
  /// entre [producerCicloMinDias] e [producerCicloMaxDias].
  Future<void> savePlanting({
    required String fieldId,
    String? dataPlantio,
    String? dataEmergencia,
    String? cicloDias,
    String? material,
  });
}

const producerCicloMinDias = 30;
const producerCicloMaxDias = 365;
