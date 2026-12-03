# AGENTS.md — dashboard

## Bounded context

`dashboard/` consolida métricas, KPIs e adaptadores de localização.
O painel analítico (`analytics/` + `presentation/painel_screen.dart`) é somente leitura.

## Rota

`/painel` é L1, irmã de `/agenda`. A raiz continua `/map`.
`/dashboard` segue aposentada como namespace central.
Entrada: item Painel no menu do consultor. O produtor não vê o item e o acesso da rota já o devolve ao mapa.

## Contratos e dependências

- `IClientLookup` — clientes ativos para buscar ocorrências e fazendas.
- `IOccurrenceRead` — ocorrências por cliente. Severidade lida de `metricasJson` (o campo `severity` do DTO chega nulo no adapter).
- `IFieldLookup` — talhões e bbox para foco no mapa.
- `IFarmLookup` — nome da fazenda. Falha aqui não derruba o painel.
- `IVisitSessionLookup` — sessões do usuário atual (`areaId` = id do talhão).
- Não importa `modules/*`.

## Decisões (uma linha)

- Pressão de pragas: conta `doenca` / `insetos` / `daninhas` (e aliases) na janela de 90 dias; categoria desconhecida não vira doença.
- Estádio da lavoura: distribuição de `estadioFenologico` nas ocorrências da janela. Série NDVI ficou de fora — `INdviLatestLookup.getLatest` devolve um ponto e pode gerar máscara em disco.
- Suas visitas: sessões do usuário atual, não a equipe. O contrato não traz outros agrônomos nem data/tipo do evento de agenda.
- Camadas: catálogo somente leitura de `LayerType`. Não grava `activeLayerProvider`. Troca continua no mapa.
- Áreas com dano: talhão com praga e incidência/severidade 1–3 no `metricasJson`. Sem nível não entra.
- Áreas sem visita: talhão de `listAll` cujo id não aparece em `areaId` de visita da janela. Visita ativa conta mesmo se começou antes.
- Foco no mapa: centro do bbox via `/map?modo=foco`, rota que já existe.
- Clima: fora. O módulo foi removido e não há série cruzada com praga.
- Sem aplicação: fora. Não há entidade de aplicação de produto. `EventType.aplicacao` e a ordem de aplicação da ocorrência não registram produto aplicado no talhão.
- Estado: `painelSnapshotProvider` é `autoDispose`. Perda de estado é segura. Nada é gravado.
- Gráfico: barra proporcional no card. A agregação já vem pronta; não há série temporal para `fl_chart`.

## Proibido

- Importar diretamente módulos de domínio para calcular KPI.
- Persistir dados derivados como se fossem fonte de verdade.
- Criar regras de negócio que pertencem a agenda, visitas ou carteira.
- Inventar aplicação, clima ou histórico NDVI.

## Qualidade obrigatória

- Métricas derivadas dos contratos acima.
- Testes: `test/modules/dashboard/`.
- Rodar `flutter analyze lib/modules/dashboard/` e `./tool/arch_check.sh`.
