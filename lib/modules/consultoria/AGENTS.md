# AGENTS.md — consultoria

## Bounded context

`consultoria/` e o dominio tecnico de clientes, fazendas, talhoes, ocorrencias, publicacoes e relatorios de visita.

## Contratos e dependencias

- Pode implementar/consumir contratos neutros em `core/contracts`: `IClientLookup`, `IFarmLookup`, `IFieldLookup`, `IVisitSessionLookup`, `IReportWriter`.
- Deve manter comunicacao com agenda, drawing e visitas por contratos.

## Proibido

- Importar `modules/drawing`.
- Recriar `lib/modules/consultoria/agenda/`; este modulo foi deletado.
- Referenciar `lib/modules/reports/`; usar `relatorios/`.
- Fazer hard delete de dados sincronizaveis.

## Qualidade obrigatoria

- Entidades persistidas exigem `user_id` e `sync_status`.
- Ocorrencias e relatorios devem preservar trilha de sync e exclusao logica.
- Testes esperados: `test/modules/consultoria/`.
- Rodar `flutter analyze lib/modules/consultoria/` e `./tool/arch_check.sh`.

## Restore / sync agronômico (REGRA-RESTORE-1)

Push de cliente/fazenda/talhão é **só PT** (`nome`, `telefone`, `cidade`, `uf`, `cliente_id`, `fazenda_id`, `area_produtiva`). Aliases EN no upsert geram PGRST204 e esvaziam o live.
Validação: `flutter test test/regression/consultoria/agronomic_restore_push_regression_test.dart` (BUG-011) + `arch_check.sh` REGRA-RESTORE-1.
Não grep o mapper inteiro: pull ainda aceita `name` legado.

## Relatorios — cautela (IPA 210)

`relatorios/` herda chrome de `showSoloForteSheet` — regressao visual pode ocorrer **sem commit em relatorios/**.

- Sheets: `relatorios_page.dart` usa `Colors.transparent` — conteudo interno deve usar `soloForteSheetIsIos(context)` para cores
- HTML: logo SoloForte obrigatorio (`.cursor/rules/soloforte-designer.mdc`)
- Export iPad: `resolveSharePositionOrigin()`
- Filtro produtor/`clientId` em listas e export
- Sem import direto `modules/marketing/` (ADR-050)
- Doc: `.agent/AUDITORIA_REGRESSAO_IPA210.md`


## Relatório combinado — gráficos de evolução (ADR-084)

- Capítulos `evolucao` (um talhão) e `pressao` (o cliente) entram **desmarcados** na lista do combinado; o consultor escolhe.
- Chave salva: `evolucao:<talhão>:<yyyy-MM-dd>:<yyyy-MM-dd>` e `pressao:<cliente>:<início>:<fim>` (`EvolutionChapterKey`). Guarda talhão + período; o gráfico é **recalculado ao abrir**. Sem coluna nova em `relatorios_combinados`.
- Dados: `infra/evolution_report_data.dart` lê só contratos (`IOccurrenceRead`, `IFieldLookup`, `IFarmLookup`, `INdviSeriesLookup` — NDVI só do cache) e a mesma regra do Resumo da lavoura (`core/domain/client_field_scope.dart`, `field_evolution_aggregate.dart`). Sem import de `modules/dashboard/`.
- Gráficos: `infra/evolution_svg_renderer.dart` — SVG inline em Dart puro (WebView, PDF e link público); escapa nomes; sem dado = texto do próximo passo.
