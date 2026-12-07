# ADR-063 — Ocorrência Plantio em duas fases (Execução + Emergência)

**Data:** 17/11/2026  
**Status:** APROVADO  
**Módulos:** `consultoria/occurrences/`, `core/database/`, Supabase `occurrences`

## Contexto

Plantio na visita pode ser registrado em dois momentos: acompanhamento da
semeadura (execução) e validação da emergência em visita posterior. Às vezes o
consultor só confere a emergência, sem ter acompanhado o plantio.

O formulário único e longo misturava execução e emergência e sugeria
`data_plantio` como pré-requisito implícito para salvar.

## Decisão

1. **Duas fases no UX** — seções Execução e Emergência sempre abertas no card
   Plantio, sem sanfona e sem linha de resumo que repita cultivar, safra ou
   DAP. O chip de status permanece. Atalho “Acompanhar emergência” sugere a
   data de hoje e leva o scroll até a data de emergência, sem esconder a
   Execução. DAP e DAE ficam dentro do cartão da data a que pertencem. O campo
   Ciclo não repete “N dias” embaixo. Estande continua um só: “planejado” na
   Execução enquanto houver data de plantio e a emergência ainda não tiver
   começado; “observado” na Emergência nos demais casos.
2. **Estados derivados (não persistidos)** — chip de status:
   `Validação pendente` | `Execução não acompanhada` | `Completo`, calculado
   dos campos preenchidos.
3. **SQLite v55** — `occurrences.data_validacao TEXT` (ISO `yyyy-MM-dd`),
   `occurrences.avaliacao_emergencia TEXT` (`boa` | `ruim`, mesmo sanitizer de
   `avaliacao_plantio`).
4. **Supabase** — `20261117_occurrences_plantio_validacao.sql` com
   `add column if not exists`. Sync no mesmo tier dos campos de plantio v47/v51.
5. **Salvar Plantio** — permitido com execução **ou** emergência **ou**
   cultivar + emergência; emergência-only **sem** exigir `data_plantio`.
6. **Write-back talhão** — inalterado na política ADR-059: categoria plantio,
   parcial permitido (emergência-only pode gravar datas/cultura sem plantio).
7. **Detalhe** — linhas “Validação (visita)” e “Avaliação da emergência” quando
   preenchidas.

## Não-objetivos

- Enum ou coluna de “fase” no banco.
- Alterar outras categorias de ocorrência (ADR-059).
- Relatório HTML neste ciclo.
- Segundo campo de estande: continua `estande_plantas` (planejado vs observado
  só no rótulo da UI).

## Consequências

- Ocorrências legadas sem validação ficam com `data_validacao` e
  `avaliacao_emergencia` nulos até nova edição.
- Migration Supabase deve estar aplicada antes do push dos novos campos.
- Emenda 07/12/2026: a decisão 1 deixa o resumo e as sanfonas. As duas fases
  ficam sempre visíveis. Schema, chip, salvar e o estande único não mudam.