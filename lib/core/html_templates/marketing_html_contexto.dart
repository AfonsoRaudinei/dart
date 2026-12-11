part of 'marketing_html_renderer.dart';

/// Título do timbre: nome do cliente, ou a fazenda quando o nome falta.
String _tituloHtml(Map<String, dynamic> data) {
  final cliente = (data['cliente_nome'] as String?)?.trim() ?? '';
  if (cliente.isNotEmpty) return RelatorioHtmlRenderer.escapeHtml(cliente);
  return MarketingHtmlRenderer._esc(data, 'produtor_fazenda');
}

String _tituloBruto(Map<String, dynamic> data) {
  final cliente = (data['cliente_nome'] as String?)?.trim() ?? '';
  if (cliente.isNotEmpty) return cliente;
  return (data['produtor_fazenda'] as String?)?.trim() ?? '';
}

/// Contexto: fazenda (se for outro texto que o título) · extra · município · data.
String _contexto(Map<String, dynamic> data, {String extra = ''}) {
  final fazenda = (data['produtor_fazenda'] as String?)?.trim() ?? '';
  final titulo = _tituloBruto(data);
  final mostraFazenda =
      fazenda.isNotEmpty && fazenda.toLowerCase() != titulo.toLowerCase();
  final dataCase = MarketingHtmlRenderer._parseDate(
    data['data_case'] as String?,
  );
  const chavesDetalhe = ['fazenda_nome', 'nome_talhao'];
  final detalhes = chavesDetalhe
      .map((key) => (data[key] as String?)?.trim() ?? '')
      .where((value) => value.isNotEmpty);
  return [
        if (mostraFazenda) fazenda,
        extra,
        ...detalhes,
        data['localizacao_texto'] as String?,
      ]
      .map((value) => value?.trim() ?? '')
      .where((value) => value.isNotEmpty)
      .map(RelatorioHtmlRenderer.escapeHtml)
      .followedBy([if (dataCase.isNotEmpty) dataCase])
      .join(' · ');
}
