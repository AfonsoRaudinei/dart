# ADR-084 — Série de evolução do talhão (Resumo da lavoura e Relatórios)

**Status:** Proposto · Dez/2026
**Módulos afetados:** `core/domain`, `core/contracts`, `dashboard`, `consultoria/relatorios`, `consultoria/occurrences` (adapter), `ndvi` (adapter), `drawing` (adapter)
**Schema:** sem mudança (continua v65)

## Contexto

O Resumo da lavoura (`/painel`, `dashboard/analytics/`) mostra a evolução como **foto**:

- `_evolution` guarda só a **última** ocorrência com estádio por talhão;
- `FieldNdvi` é **uma** imagem ("Uma imagem NDVI. Não é série.");
- a janela é fixa (`kPainelWindowDays = 30`);
- estádios são texto livre ordenados por contagem, não pela fenologia;
- pressão de pragas é contagem, sem tendência;
- os "gráficos" são barras (`_CountBar`); `fl_chart` existe no projeto mas não é usado no painel.

Os Relatórios (`consultoria/relatorios/`) são HTML (PDF via `printing`, link público) e não têm nenhum gráfico.

Dados que já existem e não chegam ao painel:

| Dado | Onde está hoje | Por que não chega |
|---|---|---|
| Histórico do mesmo pino (`group_id`, v64) | `Occurrence.groupId`, `resolveOccurrenceGroupId` | `OccurrenceSummary` não expõe |
| Histórico NDVI por talhão | `ndvi_cache` / `NdviLocalDatasource.getAll` | `INdviLatestLookup` só devolve uma imagem |
| Plantio, emergência e ciclo do talhão | `drawings` (ADR-062 / ADR-074) | `FieldSummary` não expõe; `IProducerCropCalendar` é do lado do produtor (`listForProducer`) |
| Severidade 1–3 por métrica | `metricasJson` | usada só no corte "dano ≥ 2" |

O `dashboard/AGENTS.md` deixa NDVI e "relatórios HTML/PDF" fora do escopo do painel sem ADR, e manda não fundir Painel (derivado) com Relatórios (persistido). Este ADR abre esse escopo **só para leitura** e mantém a separação.

## Decisão

### 1. Modelo neutro de série em `core/domain/`

Novo arquivo `core/domain/field_evolution_series.dart` — tipos puros, sem Flutter, sem I/O.

```dart
class EvolutionPeriod { DateTime start; DateTime end; }   // fechado nos dois lados

enum EvolutionPestKind { doenca, insetos, daninhas }

class EvolutionPoint {
  DateTime at;                       // data local do registro
  String? stageLabel;                // como gravado
  int? stageOrder;                   // posição em kEstadios (ver §3); null = desconhecido
  String? expectedStageCode;         // suggestedEstadioForDae(dae); null sem DAE ou não-soja
  int? dae;                          // dias após emergência; null sem emergência
  Map<EvolutionPestKind, int> pressure; // nível máximo 1–3 no dia, por tipo
  double? ndviMean;                  // média da imagem desse dia, se houver
  List<String> occurrenceIds;        // rastreio para drill-down
}

class FieldEvolutionSeries {
  String fieldId; String fieldName; String? farmName;
  String? crop; DateTime? plantio; DateTime? emergencia; int? cicloDias;
  EvolutionPeriod period;
  List<EvolutionPoint> points;       // ordenado por `at`, um ponto por dia
  List<PinTrack> pins;               // um por groupId com ≥ 2 registros
}

class PinTrack { String groupId; EvolutionPestKind? kind; List<(DateTime, int?)> levels; }
```

Regras:

- **Um ponto por dia local** por talhão; ocorrências e imagens do mesmo dia se fundem.
- Nível de pressão = `severity` gravada → senão maior slider de `metricasJson` (mesma regra de `pressureLevel` de hoje, movida para `core/domain`).
- NDVI `0/0/0` é amostra falha e fica de fora (regra já existente no loader).
- Sem dado = `null`. Nunca interpolar nem preencher ponto fictício.
- A série **não é persistida** nem sincronizada.

### 2. Agregação pura em `core/domain/`

`buildFieldEvolutionSeries({period, occurrences, fields, farms, ndviByField})` em `core/domain/field_evolution_aggregate.dart`. Função pura, testada em `test/core/domain/`.

Fica em `core/` porque tem **dois consumidores de módulos diferentes** (dashboard e consultoria/relatorios) e nenhum pode importar o outro. `dashboard/analytics/painel_aggregate.dart` passa a usar o mesmo helper para `pressureLevel`/`maxSeveritySlider`/`pestKindOf` (move sem mudar comportamento; testes atuais do painel continuam verdes).

### 3. Ordem fenológica

**Reaproveita** `core/domain/soy_phenology.dart` (ADR-062) — não cria tabela nova:

- Ordem = posição do estádio em `kEstadios` (VE…R8, 18 entradas). A lista já está em ordem fenológica; `dap` **não** serve de ordem porque não é monotônico (R6/R7 abaixo de R5.5).
- Estádio esperado = `suggestedEstadioForDae(dae:, cultura:)`; DAE = `soyCalendarAgeDays(emergencia, dia do ponto)`; datas ISO do talhão via `parseSoyIsoDate`.
- Único acréscimo no arquivo: função pura `soyEstadioIndexOf(String? raw)` que normaliza o texto gravado (`v3`, `V 3`, `V3 - terceiro trifólio`, nome completo `VE - Emergência`) e casa por `code`. Texto que não casa → `null` e o rótulo original é mostrado.
- Cultura informada que não seja soja → sem ordem nem estádio esperado (mesma regra de `suggestedEstadioForDae`). Outras culturas: fora deste ADR.

### 4. Contratos (todos os campos novos opcionais)

| Mudança | Arquivo | Implementador |
|---|---|---|
| `OccurrenceSummary.groupId` (`String?`) | `core/contracts/i_occurrence_read.dart` | `consultoria/occurrences/infra/occurrence_read_adapter.dart` preenche com `resolveOccurrenceGroupId` |
| `FieldSummary.dataPlantio`, `dataEmergencia` (`DateTime?`), `cicloDias` (`int?`) | `core/contracts/i_field_lookup.dart` | adapter de `drawing/` lê os campos já gravados no desenho (ADR-062); registro do produtor (ADR-074) só quando o desenho vier vazio |
| Novo `INdviSeriesLookup.getSeries(fieldId, {from, to, spectralIndex})` → `List<NdviPointSummary>` (`imageDate`, `ndviMean`, `ndviMin`, `ndviMax`, `source`) | `core/contracts/i_ndvi_series_lookup.dart` + `_provider.dart` | `ndvi/infra/ndvi_series_lookup_adapter.dart` sobre `NdviLocalDatasource.getAll` |

`INdviSeriesLookup` é **somente cache local**: não chama satélite, não dispara `ensureImageForDate`, não grava. Imagem que falta é ponto sem NDVI. `INdviLatestLookup` não muda.

### 5. Resumo da lavoura (dashboard)

- `painel_loader.dart` lê `INdviSeriesLookup` (mesma concorrência `kPainelNdviConcurrency`) e chama `buildFieldEvolutionSeries`.
- `PainelSnapshot` ganha `List<FieldEvolutionSeries> series`; `evolution` (última foto) continua para compatibilidade até a UI migrar.
- Período selecionável: 7 · 30 · 90 dias · safra (a partir de `dataPlantio`; sem plantio, opção desabilitada). Parâmetro do `painelSnapshotProvider` (family), não persistido. Padrão continua 30 dias.
- Gráficos com `fl_chart`, cores do Design System (sem alterar tema):
  1. Linha do tempo do talhão — NDVI em linha, estádios como marcos, ocorrências como pontos por nível.
  2. Pressão por semana empilhada por tipo, com tendência contra o período anterior de mesmo tamanho.
  3. Mapa de calor talhão × semana (nível máximo).
  4. Ritmo: `stageOrder` observado × `expectedStageCode` pelo DAE (só soja com emergência gravada).
- Toque mantém o deep link `context.go('/map?modo=foco&lat=…&lng=…')`. Nenhuma rota nova.

### 6. Relatórios (consultoria/relatorios)

- Novo renderizador **SVG em Dart puro** `consultoria/relatorios/infra/evolution_svg_renderer.dart`: recebe `FieldEvolutionSeries`, devolve `String` SVG inline. Sem `fl_chart`, sem captura de tela, sem rede — funciona no WebView, no PDF (`printing`) e no link público.
- Capítulos novos no composer do relatório combinado: "Evolução do talhão", "Pressão no período", "Ritmo da safra". A chave salva em `chapterKeys` carrega **talhão + período**; o gráfico é recalculado ao abrir, como o combinado já faz ("O HTML não é congelado — só chaves estáveis"). Nenhuma coluna nova em `relatorios_combinados`.
- Logo SoloForte obrigatório e filtro por `clientId` continuam (regras IPA 210).
- Painel e Relatório **não se importam**: ambos dependem só de `core/domain` + `core/contracts`.

## Fora de escopo

- Migration, schema novo, cache de série, backfill de `field_id` ou `group_id`.
- Busca de NDVI no satélite a partir do painel ou do relatório.
- Previsão, clima, interpolação, "estádio esperado" por modelo agronômico além de DAE simples.
- Fenologia de culturas que não sejam soja.
- Alterar `smart_button.dart`, tema, chrome do mapa, rotas sob `/map`.
- Gravar em `drawings` ou em qualquer tabela de produção (REGRA-AGENTE-DRAWINGS-1).

## Consequências

- Os mesmos números aparecem no Resumo e no Relatório, porque vêm da mesma função.
- O painel fica mais caro de montar (N talhões × leitura local de série). Mitigação: só cache SQLite, concorrência limitada, `autoDispose`.
- Talhão sem emergência gravada não tem DAE nem gráfico de ritmo — a UI diz o próximo passo ("Informe a emergência no talhão"), sem número inventado.
- Ocorrências antigas sem `group_id` viram trilha de um registro só (`resolveOccurrenceGroupId` devolve o próprio id) e não geram `PinTrack`.
- `dashboard/AGENTS.md` deve ser atualizado no PR da fase 4: "NDVI (série de cache, leitura)" sai de fora de escopo.

## Entrega em fases (um PR cada, revisor em DIFF, `arch_check.sh` Exit 0)

| Fase | Conteúdo | Toca |
|---|---|---|
| 1 | Este ADR | `docs/` |
| 2 | Contratos (§4) + adapters + testes de contrato | `core/contracts`, adapters em `consultoria/occurrences`, `drawing`, `ndvi` |
| 3 | Modelo e agregação (§1–2), `soyEstadioIndexOf` em `soy_phenology.dart` (§3) + mover helpers de pressão | `core/domain`, `dashboard/analytics` |
| 4 | Gráficos e seletor de período no Resumo (§5) + `dashboard/AGENTS.md` | `dashboard/` |
| 5 | Renderizador SVG e capítulos do combinado (§6) | `consultoria/relatorios/` |

## Testes esperados

- `test/core/domain/field_evolution_aggregate_test.dart` — fusão por dia, nível por severity × slider, NDVI 0/0/0 descartado, período fechado, sem pontos fictícios.
- `test/core/domain/soy_phenology_test.dart` (existente, ampliado) — `soyEstadioIndexOf`: normalização, nome completo, desconhecidos; ordem segue `kEstadios`.
- `test/modules/dashboard/painel_*` — regressão do snapshot atual intacta.
- `test/modules/consultoria/relatorios/evolution_svg_renderer_test.dart` — SVG válido, série vazia gera estado vazio legível, escape de nomes.
