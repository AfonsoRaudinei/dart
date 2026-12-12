import '../../domain/entities/marketing_case.dart';
import '../../domain/enums/case_tipo.dart';

/// Limpa os campos que não pertencem ao tipo do case antes de salvar a edição.
MarketingCase sanitizeCaseParaTipo(MarketingCase marketingCase) {
  final json = <String, dynamic>{
    ...marketingCase.toJson(),
    'user_id': marketingCase.ownerUserId,
    'avaliacoes': marketingCase.avaliacoes
        .map((item) => item.toJson())
        .toList(),
  };

  switch (marketingCase.tipo) {
    case CaseTipo.resultado:
      json['foto_antes_url'] = null;
      json['foto_depois_url'] = null;
      json['ganho_produtividade'] = null;
      json['economia_gerada'] = null;
      json['parametros_json'] = null;
      json['avaliacoes'] = <Map<String, dynamic>>[];
      json['avaliacoes_json'] = null;
      break;
    case CaseTipo.antesDepois:
      json['foto_principal_url'] = null;
      json['fotos_resultado_json'] = null;
      json['quantidade_produzida'] = null;
      json['prod_sem_produto'] = null;
      json['prod_com_produto'] = null;
      json['unidade_produtividade'] = null;
      json['custo_produto_por_ha'] = null;
      json['valor_grao'] = null;
      json['roi_investimento'] = null;
      json['roi_retorno'] = null;
      json['roi_calculado'] = null;
      json['story_linhas_json'] = null;
      json['avaliacoes'] = <Map<String, dynamic>>[];
      break;
    case CaseTipo.avaliacao:
      json['foto_principal_url'] = null;
      json['fotos_resultado_json'] = null;
      json['quantidade_produzida'] = null;
      json['prod_sem_produto'] = null;
      json['prod_com_produto'] = null;
      json['unidade_produtividade'] = null;
      json['custo_produto_por_ha'] = null;
      json['valor_grao'] = null;
      json['roi_investimento'] = null;
      json['roi_retorno'] = null;
      json['roi_calculado'] = null;
      json['foto_antes_url'] = null;
      json['foto_depois_url'] = null;
      json['ganho_produtividade'] = null;
      json['economia_gerada'] = null;
      json['parametros_json'] = null;
      json['story_linhas_json'] = null;
      break;
  }

  return MarketingCase.fromJson(json);
}
