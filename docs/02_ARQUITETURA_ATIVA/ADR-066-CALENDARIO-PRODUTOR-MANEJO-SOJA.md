# ADR-066 — Calendário do produtor: manejo da soja (Plantios)

**Status:** ATIVO  
**Data:** Nov/2026  
**Relacionados:** ADR-062 · ADR-038 · ADR-059

## Contexto

A aba Plantios (`/produtor/calendario`) já lista talhões do mapa com plantio,
ciclo e emergência editável. O manejo agronômico da soja (emergência calculada,
fungicidas, dessecação e colheita) exige cronograma derivado de parâmetros por
fazenda e datas do talhão.

## Decisão

1. Emergência na aba Plantios passa a ser **100% calculada** (`plantio +
   parâmetro`). A coluna `data_emergencia` permanece no mapa para outras
   telas; `saveOwnPlanting` ainda aceita emergência, mas a UI Plantios não
   edita.
2. Cálculo puro em `lib/core/domain/soy_manejo_schedule.dart` com defaults
   5, 25, 5, 15, 5 e cores de proximidade (#FFE0B2 … #E2F0D9).
3. Parâmetros por fazenda em SQLite `farm_soy_manejo_params` (v58), espelho
   Supabase tier 1 (`FarmSoyManejoParamsSyncModule`).
4. `ProducerCropPlanting` ganha `farmId` e `material` (cultivar). O adapter
   lê `fazenda_id` e `material` de `drawings`.
5. UI Plantios: filtro fazenda + cultivar, sheet Parâmetros, lista ou
   calendário mensal, sheet de cronograma por talhão, próximas atividades e
   legenda DAP/DAE. Sem notificações push.
6. Empty state: a lista mostra todos os talhões do mapa; sem talhão, a
   mensagem diz o próximo passo (`docs/UX_TOM_DE_VOZ.md`): “Você ainda não tem
   talhão no mapa. Desenhe um ou vincule sua propriedade.”

## Não-objetivos

- Alterar Visitas, Estádios, segmented do calendário ou FAB.
- Catálogo de produtos ou defensivos por nome.