# ADR-073 — Ocorrências e cases marcados no calendário da agenda

**Status:** Aceito  
**Data:** Dez/2026  
**Relacionados:** ADR-024 · ADR-050 · ADR-060 (visita de campo na agenda)

## Contexto

O calendário da agenda desenhava só eventos. Ocorrências e cases registrados em
campo não apareciam nos dias.

## Decisão

1. Contrato neutro `core/contracts/calendar_marks.dart` (`CalendarMark`).
2. `consultoria/occurrences/infra` converte as ocorrências do usuário; o
   `main.dart` registra o provider. `agenda/` não importa outro módulo.
3. Cases vêm de `marketingCaseReportsListProvider` (ADR-050), só os do próprio
   usuário e os rascunhos locais.
4. Somente leitura: nada vira evento, nada é copiado, sem mudança de schema.
5. A data do marcador é a de registro, no horário local.
6. Filtro por cliente vale para os marcadores. Filtro por tipo, situação ou
   fazenda os esconde.
7. Tocar no item leva ao ponto no mapa (`/map?modo=foco`), com `context.go()`.

## Não-objetivos

- Não abrir a tela do registro a partir da agenda.
- Não incluir marcadores nos relatórios, indicadores ou exportação da agenda.
