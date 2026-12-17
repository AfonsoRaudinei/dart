import '../../domain/entities/parametro_comparativo.dart';

int _novoCaseFotoSlotSeq = 0;

/// Como as fotos da avaliação se relacionam. Não muda o tipo gravado do case.
enum ModoComparativoAvaliacao { antesDepois, mesmoDia }

/// Rótulo padrão do slot. O terceiro slot não tem padrão.
String rotuloPadraoComparativo(ModoComparativoAvaliacao modo, int index) {
  if (index == 0) {
    return modo == ModoComparativoAvaliacao.mesmoDia ? 'A' : 'Antes';
  }
  if (index == 1) {
    return modo == ModoComparativoAvaliacao.mesmoDia ? 'B' : 'Depois';
  }
  return '';
}

/// Aplica o modo em cada comparação, sem recriar a lista.
void aplicarModoNasComparacoes(
  List<NovoCaseComparacao> comparacoes,
  ModoComparativoAvaliacao modo,
) {
  for (var i = 0; i < comparacoes.length; i++) {
    comparacoes[i] = comparacoes[i].copyWith(
      fotos: aplicarModoNosRotulos(comparacoes[i].fotos, modo),
    );
  }
}

/// Troca só o rótulo que ainda é o padrão do outro modo. Nome escrito fica.
List<NovoCaseFotoSlot> aplicarModoNosRotulos(
  List<NovoCaseFotoSlot> fotos,
  ModoComparativoAvaliacao destino,
) {
  final origem = destino == ModoComparativoAvaliacao.mesmoDia
      ? ModoComparativoAvaliacao.antesDepois
      : ModoComparativoAvaliacao.mesmoDia;
  return [
    for (var i = 0; i < fotos.length; i++)
      if (fotos[i].rotulo.trim() == rotuloPadraoComparativo(origem, i) &&
          rotuloPadraoComparativo(origem, i).isNotEmpty)
        fotos[i].copyWith(rotulo: rotuloPadraoComparativo(destino, i))
      else
        fotos[i],
  ];
}

/// O chip acompanha A/B quando os rótulos ainda são esses. O resto fica em
/// Antes e depois, sem reescrever um nome que a pessoa escolheu.
ModoComparativoAvaliacao inferirModoComparativo(
  List<NovoCaseComparacao> comparacoes,
) {
  if (comparacoes.isEmpty || comparacoes.first.fotos.isEmpty) {
    return ModoComparativoAvaliacao.antesDepois;
  }
  final fotos = comparacoes.first.fotos;
  final ladoA = fotos.first.rotulo.trim();
  final ladoB = fotos.length > 1 ? fotos[1].rotulo.trim() : '';
  final pareceMesmoDia = ladoA == 'A' || ladoB == 'B';
  final pareceAntesDepois = ladoA == 'Antes' || ladoB == 'Depois';
  if (pareceMesmoDia && !pareceAntesDepois) {
    return ModoComparativoAvaliacao.mesmoDia;
  }
  return ModoComparativoAvaliacao.antesDepois;
}

/// Slot de foto dentro de um bloco de comparação (1 a 3 por bloco).
class NovoCaseFotoSlot {
  final String id;
  final String rotulo;
  final String? url;

  NovoCaseFotoSlot({String? id, required this.rotulo, this.url})
    : id = id ?? 'foto-${_novoCaseFotoSlotSeq++}';

  NovoCaseFotoSlot copyWith({
    String? rotulo,
    String? url,
    bool clearUrl = false,
  }) {
    return NovoCaseFotoSlot(
      id: id,
      rotulo: rotulo ?? this.rotulo,
      url: clearUrl ? null : url ?? this.url,
    );
  }
}

/// Comparação extra: já nasce com a data de agora.
NovoCaseComparacao novaComparacaoExtra({
  required String id,
  required ModoComparativoAvaliacao modo,
}) {
  return NovoCaseComparacao(id: id, modo: modo, dataComparacao: DateTime.now());
}

/// Bloco de comparação no formulário (estado local do sheet).
class NovoCaseComparacao {
  final String id;
  final List<NovoCaseFotoSlot> fotos;
  final String texto;
  final List<ParametroComparativo> parametros;
  final String? parametroSelecionadoId;
  final DateTime? dataComparacao;
  final double? latitude;
  final double? longitude;

  NovoCaseComparacao({
    required this.id,
    List<NovoCaseFotoSlot>? fotos,
    String? fotoAntesUrl,
    String? fotoDepoisUrl,
    this.texto = '',
    List<ParametroComparativo>? parametros,
    this.parametroSelecionadoId,
    this.dataComparacao,
    this.latitude,
    this.longitude,
    ModoComparativoAvaliacao modo = ModoComparativoAvaliacao.antesDepois,
  }) : fotos = List<NovoCaseFotoSlot>.unmodifiable(
         _fotosIniciais(fotos, fotoAntesUrl, fotoDepoisUrl, modo),
       ),
       parametros = parametros ?? const [];

  /// Primeiro slot, para compatibilidade com quem lia o par fixo.
  String? get fotoAntesUrl => fotos.isNotEmpty ? fotos.first.url : null;

  /// Segundo slot, se o bloco tiver pelo menos duas fotos.
  String? get fotoDepoisUrl => fotos.length > 1 ? fotos[1].url : null;

  bool get temAlgumaFoto {
    for (final slot in fotos) {
      final url = slot.url?.trim();
      if (url != null && url.isNotEmpty) return true;
    }
    return false;
  }

  NovoCaseComparacao copyWith({
    String? id,
    List<NovoCaseFotoSlot>? fotos,
    String? texto,
    List<ParametroComparativo>? parametros,
    String? parametroSelecionadoId,
    bool clearParametroSelecionado = false,
    String? fotoAntesUrl,
    String? fotoDepoisUrl,
    bool clearFotoAntes = false,
    bool clearFotoDepois = false,
    DateTime? dataComparacao,
    double? latitude,
    double? longitude,
  }) {
    var nextFotos = fotos ?? this.fotos;
    final atualizaUrlLegada =
        fotos == null &&
        (clearFotoAntes ||
            fotoAntesUrl != null ||
            clearFotoDepois ||
            fotoDepoisUrl != null);
    if (atualizaUrlLegada) {
      nextFotos = [
        for (var i = 0; i < this.fotos.length; i++)
          if (i == 0 && (clearFotoAntes || fotoAntesUrl != null))
            this.fotos[i].copyWith(url: fotoAntesUrl, clearUrl: clearFotoAntes)
          else if (i == 1 && (clearFotoDepois || fotoDepoisUrl != null))
            this.fotos[i].copyWith(
              url: fotoDepoisUrl,
              clearUrl: clearFotoDepois,
            )
          else
            this.fotos[i],
      ];
    }
    return NovoCaseComparacao(
      id: id ?? this.id,
      fotos: nextFotos,
      texto: texto ?? this.texto,
      parametros: parametros ?? this.parametros,
      parametroSelecionadoId: clearParametroSelecionado
          ? null
          : parametroSelecionadoId ?? this.parametroSelecionadoId,
      dataComparacao: dataComparacao ?? this.dataComparacao,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }

  static List<NovoCaseFotoSlot> _fotosIniciais(
    List<NovoCaseFotoSlot>? fotos,
    String? fotoAntesUrl,
    String? fotoDepoisUrl,
    ModoComparativoAvaliacao modo,
  ) {
    if (fotos == null || fotos.isEmpty) {
      return [
        NovoCaseFotoSlot(
          rotulo: rotuloPadraoComparativo(modo, 0),
          url: fotoAntesUrl,
        ),
        NovoCaseFotoSlot(
          rotulo: rotuloPadraoComparativo(modo, 1),
          url: fotoDepoisUrl,
        ),
      ];
    }
    if (fotos.length <= 3) return List<NovoCaseFotoSlot>.from(fotos);
    return List<NovoCaseFotoSlot>.from(fotos.take(3));
  }
}
