/// Trecho transparente da imagem, dentro do talhão.
const kNdviCloudLegendLabel = 'Sem cor: nuvem ou sombra';

/// As cinco classes que a Edge Function `ndvi-fetch` pinta no PNG, da mais alta
/// para a mais baixa. As cores são as dos evalscripts: quem mudar lá muda aqui
/// (`test/supabase/ndvi_fetch_contract_test.dart` compara os dois).
enum NdviColorClass {
  alto('Alto', 'acima de 0,6', 0xFF1A991A),
  bom('Bom', '0,4 a 0,6', 0xFF99E633),
  intermediario('Intermediário', '0,2 a 0,4', 0xFFFFCC00, 0xFFD9EB59),
  baixo('Baixo', '0 a 0,2', 0xFFFF4D00),
  muitoBaixo('Muito Baixo', 'abaixo de 0', 0xFF800000);

  const NdviColorClass(
    this.label,
    this.range,
    this._argb, [
    this._refinedArgb,
  ]);

  final String label;

  /// Faixa de NDVI da classe, já em texto.
  final String range;

  final int _argb;
  final int? _refinedArgb;

  /// [refined] é a imagem do plano Ouro, que muda só a faixa 0,2 a 0,4.
  int argb({required bool refined}) =>
      refined ? _refinedArgb ?? _argb : _argb;
}
