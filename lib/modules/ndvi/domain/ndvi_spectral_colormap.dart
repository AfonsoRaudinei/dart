import 'package:soloforte_app/core/contracts/ndvi_spectral_index.dart';
import 'package:soloforte_app/modules/ndvi/domain/ndvi_color_class.dart';

/// Uma classe de cor da rampa Sentinel, alinhada ao evalscript do índice.
class NdviSpectralColorClass {
  const NdviSpectralColorClass({
    required this.key,
    required this.label,
    required this.range,
    required this.argb,
    this.refinedArgb,
    this.countsAsLowVigorOrWaterStress = false,
  });

  final String key;
  final String label;
  final String range;
  final int argb;
  final int? refinedArgb;
  final bool countsAsLowVigorOrWaterStress;

  int colorArgb({required bool refined}) =>
      refined ? refinedArgb ?? argb : argb;
}

/// Rótulo da dimensão na legenda aberta (não deriva de [summary.source]).
String ndviSpectralDimensionLabel(NdviSpectralIndex index) {
  return switch (index) {
    NdviSpectralIndex.ndvi => 'Vigor',
    NdviSpectralIndex.ndre => 'Vigor — dossel fechado',
    NdviSpectralIndex.ndmi => 'Umidade da planta',
  };
}

/// Texto do percentual das duas classes mais baixas (seco / vigor baixo).
String ndviSpectralLowClassPercentLabel(NdviSpectralIndex index) {
  return switch (index) {
    NdviSpectralIndex.ndmi => '% estresse hídrico',
    _ => '% vigor baixo',
  };
}

List<NdviSpectralColorClass> ndviSpectralColormapClasses(
  NdviSpectralIndex index, {
  bool refined = false,
}) {
  if (index == NdviSpectralIndex.ndmi) {
    return _ndmiClasses;
  }
  if (index == NdviSpectralIndex.ndre) {
    return _ndreClasses;
  }
  return [
    for (final item in NdviColorClass.values)
      NdviSpectralColorClass(
        key: item.name,
        label: item.label,
        range: item.range,
        argb: item.argb(refined: false),
        refinedArgb:
            item == NdviColorClass.intermediario ? 0xFFD9EB59 : null,
        countsAsLowVigorOrWaterStress:
            item == NdviColorClass.muitoBaixo ||
            item == NdviColorClass.baixo,
      ),
  ];
}

/// NDRE: vermelho→verde (ruim→bom). Limiares 0 / 0,2 / 0,4 / 0,6 calibrados
/// para dossel fechado (faixa típica ~0,15–0,55 em soja/milho em reprodutivo).
const _ndreClasses = <NdviSpectralColorClass>[
  NdviSpectralColorClass(
    key: 'alto',
    label: 'Alto',
    range: 'acima de 0,6',
    argb: 0xFF1A991A,
  ),
  NdviSpectralColorClass(
    key: 'bom',
    label: 'Bom',
    range: '0,4 a 0,6',
    argb: 0xFF99E633,
  ),
  NdviSpectralColorClass(
    key: 'intermediario',
    label: 'Intermediário',
    range: '0,2 a 0,4',
    argb: 0xFFFFCC00,
  ),
  NdviSpectralColorClass(
    key: 'baixo',
    label: 'Baixo',
    range: '0 a 0,2',
    argb: 0xFFFF4D00,
    countsAsLowVigorOrWaterStress: true,
  ),
  NdviSpectralColorClass(
    key: 'muitoBaixo',
    label: 'Muito baixo',
    range: 'abaixo de 0',
    argb: 0xFF800000,
    countsAsLowVigorOrWaterStress: true,
  ),
];

/// NDMI: marrom (seco) → azul-esverdeado (úmido). Não reutiliza semântica NDVI.
const _ndmiClasses = <NdviSpectralColorClass>[
  NdviSpectralColorClass(
    key: 'alto',
    label: 'Muito úmido',
    range: 'acima de 0,3',
    argb: 0xFF2E859E,
  ),
  NdviSpectralColorClass(
    key: 'bom',
    label: 'Úmido',
    range: '0,15 a 0,3',
    argb: 0xFF73B89A,
  ),
  NdviSpectralColorClass(
    key: 'intermediario',
    label: 'Moderado',
    range: '0 a 0,15',
    argb: 0xFFC79448,
  ),
  NdviSpectralColorClass(
    key: 'baixo',
    label: 'Seco',
    range: '-0,15 a 0',
    argb: 0xFF945624,
    countsAsLowVigorOrWaterStress: true,
  ),
  NdviSpectralColorClass(
    key: 'muitoBaixo',
    label: 'Muito seco',
    range: 'abaixo de -0,15',
    argb: 0xFF6B381A,
    countsAsLowVigorOrWaterStress: true,
  ),
];