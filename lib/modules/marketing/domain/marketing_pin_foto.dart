import 'entities/avaliacao_item.dart';
import 'entities/marketing_case.dart';

/// Foto do pin na Avaliação (antes/depois).
/// [escolhida] só vale se ainda estiver em [todas].
/// Sem escolha válida: 2ª URL preenchida da Comparação 1, senão a 1ª.
/// [fotosPrimeiraPreenchidas] é a ordem das URLs não vazias da Comparação 1
/// (o que o save grava em fotoAntesUrl / fotoDepoisUrl).
String? resolverFotoPinAvaliacao({
  required String? escolhida,
  required List<String> fotosPrimeiraPreenchidas,
  required List<String> todas,
}) {
  final escolha = escolhida?.trim();
  if (escolha != null &&
      escolha.isNotEmpty &&
      todas.any((url) => url.trim() == escolha)) {
    return escolha;
  }
  if (fotosPrimeiraPreenchidas.length > 1) {
    return fotosPrimeiraPreenchidas[1];
  }
  if (fotosPrimeiraPreenchidas.length == 1) {
    return fotosPrimeiraPreenchidas[0];
  }
  return null;
}

/// Pin efetivo do case Antes/Depois.
/// Escolha = primeiro [AvaliacaoItem.fotoPinUrl] não vazio.
/// Sem escolha válida, a 2ª URL legada preenchida, senão a 1ª.
String? fotoPinDoCase(MarketingCase c) {
  final escolhida = primeiraFotoPin(c.avaliacoesLivres);

  final todas = <String>[];
  for (final item in c.avaliacoesLivres) {
    _acrescentar(todas, item.fotoLadoAPath);
    _acrescentar(todas, item.fotoLadoBPath);
    _acrescentar(todas, item.fotoLadoCPath);
  }
  _acrescentar(todas, c.fotoAntesUrl);
  _acrescentar(todas, c.fotoDepoisUrl);

  final primeira = <String>[];
  _acrescentar(primeira, c.fotoAntesUrl, distintas: false);
  _acrescentar(primeira, c.fotoDepoisUrl, distintas: false);

  return resolverFotoPinAvaliacao(
    escolhida: escolhida,
    fotosPrimeiraPreenchidas: primeira,
    todas: todas,
  );
}

/// Primeiro [AvaliacaoItem.fotoPinUrl] não vazio, já aparado.
String? primeiraFotoPin(Iterable<AvaliacaoItem> itens) {
  for (final item in itens) {
    final url = _urlLimpa(item.fotoPinUrl);
    if (url != null) return url;
  }
  return null;
}

/// Mantém [escolhida] só se ela ainda está em [urls]. Senão, null.
String? fotoPinSeAindaPresente(String? escolhida, Iterable<String?> urls) {
  final pin = _urlLimpa(escolhida);
  if (pin == null) return null;
  for (final raw in urls) {
    if (_urlLimpa(raw) == pin) return pin;
  }
  return null;
}

/// Grava [fotoPinUrl] só no primeiro item que ainda tem a URL em A/B/C.
/// Os demais perdem o campo, para não herdar um pin antigo.
/// Se a URL não está em nenhum item, ninguém recebe.
List<AvaliacaoItem> carimbarFotoPin(
  List<AvaliacaoItem> itens,
  String? fotoPinUrl,
) {
  final alvo = _urlLimpa(fotoPinUrl);
  var marcado = false;
  final saida = <AvaliacaoItem>[];
  for (final item in itens) {
    if (alvo != null && !marcado && _itemTemUrl(item, alvo)) {
      marcado = true;
      saida.add(item.copyWith(fotoPinUrl: alvo));
    } else {
      saida.add(item.copyWith(clearFotoPinUrl: true));
    }
  }
  return saida;
}

bool _itemTemUrl(AvaliacaoItem item, String url) {
  return _urlLimpa(item.fotoLadoAPath) == url ||
      _urlLimpa(item.fotoLadoBPath) == url ||
      _urlLimpa(item.fotoLadoCPath) == url;
}

String? _urlLimpa(String? raw) {
  final url = raw?.trim();
  if (url == null || url.isEmpty) return null;
  return url;
}

void _acrescentar(List<String> destino, String? raw, {bool distintas = true}) {
  final url = _urlLimpa(raw);
  if (url == null) return;
  if (distintas && destino.contains(url)) return;
  destino.add(url);
}
