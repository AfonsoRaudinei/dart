# ADR-044 — Whitelist oficial de StateNotifier/ChangeNotifier legados

## Status

Ativo — 2026-07-08

## Contexto

> **Nota de numeração:** Este ADR trata da whitelist Riverpod legada. O arquivo
> `ADR-044-OPERACAO-PLACEHOLDER.md` usa o mesmo prefixo numérico com escopo
> distinto (módulo `operacao/` placeholder). Não confundir os dois documentos.

O `AGENTS.md` proibia `StateNotifier`/`ChangeNotifier` "exceto 3 casos já
documentados", mas a auditoria de Jul/2026 encontrou **10 classes** em 8
arquivos. A regra e o código divergiam, tornando o enforcement ambíguo:
nem o revisor sabia quais casos eram dívida aceita e quais eram violação.

## Decisão

A whitelist oficial de notifiers legados passa a ser esta tabela.
Qualquer classe fora dela é violação de ADR-008 e bloqueia PR.

| # | Classe | Arquivo | Justificativa |
|---|---|---|---|
| 1 | `RouterNotifier` (ChangeNotifier) | `lib/core/router/router_notifier.dart` | Contrato do GoRouter (`refreshListenable` exige `Listenable`) |
| 2 | `DrawingController` (ChangeNotifier) | `lib/modules/drawing/presentation/controllers/drawing_controller.dart` | God Object legado governado (DT arch_check, 1680 linhas); migração acoplada ao split pendente |
| 3 | `DrawingGpsOrchestrator` (ChangeNotifier) | `lib/modules/drawing/presentation/controllers/drawing_gps_orchestrator.dart` | Orquestrador interno do DrawingController; migra junto com ele |
| 4 | `SyncOrchestrator` (ChangeNotifier) | `lib/core/services/sync_orchestrator.dart` | Serviço core com ciclo de vida próprio (timer + listeners fora de widgets) |
| 5 | `VisitController` (StateNotifier) | `lib/modules/visitas/presentation/controllers/visit_controller.dart` | Blindagem visitas (ADR-024); migração exige re-teste do fluxo completo |
| 6 | `ProfileNotifier` (StateNotifier) | `lib/modules/settings/presentation/providers/settings_providers.dart` | Trio de settings legado; baixo risco, migrar em lote |
| 7 | `ReportBrandingNotifier` (StateNotifier) | `lib/modules/settings/presentation/providers/settings_providers.dart` | Idem |
| 8 | `ThemeNotifier` (StateNotifier) | `lib/modules/settings/presentation/providers/settings_providers.dart` | Idem |
| 9 | `MarketingCasesNotifier` (StateNotifier) | `lib/modules/marketing/presentation/providers/marketing_providers.dart` | Módulo de baixa criticidade; migrar quando tocado |
| 10 | `LocationStateNotifier` (StateNotifier) | `lib/modules/dashboard/providers/location_providers.dart` | Consumido pelo mapa (hot path); migrar com testes de regressão de GPS |

## Consequências

- `AGENTS.md` referencia este ADR em vez do número mágico "3 casos".
- Novos `StateNotifier`/`ChangeNotifier` continuam proibidos (ADR-008);
  este documento só reconhece o estoque existente.
- Meta de redução: itens 6–9 são candidatos naturais à próxima migração
  em lote; itens 2–3 migram no split do DrawingController.

---

## Estado atual (Dez/2026)

Os 10 itens da tabela ainda existem nos arquivos citados. Há um `ChangeNotifier` a mais em `lib/`, fora desta whitelist:

- `VertexHandleDragPreview extends ChangeNotifier` em `lib/modules/drawing/presentation/widgets/vertex_handle_drag_preview.dart:19`. Instância em `DrawingController` (`drawing_controller.dart:397-398`). Consumido como `Listenable` de preview de arraste (`map_controls_overlay.dart:83`, `drawing_bottom_toolbar.dart:51`). Não é `StateNotifier`.

Onde a whitelist de 10 ainda é repetida (não editado neste passo; teto = ADRs):

- `AGENTS.md:92` — “exceto os 10 casos legados whitelisted no ADR-044”.
- `.cursor/agents/soloforte-revisor.md:234` e `agentrevisor.md:234` — lista os 10 nomes, sem `VertexHandleDragPreview`.
- `tool/arch_check.sh` não varre `extends ChangeNotifier` / `extends StateNotifier` nem cita ADR-044. `tool/perf_baseline.sh:133-140` só avisa se arquivos com `extends StateNotifier` passarem de 5 (há 4 arquivos e 6 classes; `VertexHandleDragPreview` é `ChangeNotifier`, então esse aviso não o cobre).
