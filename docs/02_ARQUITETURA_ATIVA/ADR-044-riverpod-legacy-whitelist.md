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
| 11 | `VertexHandleDragPreview` (ChangeNotifier) | `lib/modules/drawing/presentation/widgets/vertex_handle_drag_preview.dart` | Preview do arraste de vértice consumido como `Listenable`; evita notificar o `DrawingController` a cada movimento (incluído em Dez/2026) |

## Consequências

- `AGENTS.md` referencia este ADR em vez do número mágico "3 casos".
- Novos `StateNotifier`/`ChangeNotifier` continuam proibidos (ADR-008);
  este documento só reconhece o estoque existente.
- Meta de redução: itens 6–9 são candidatos naturais à próxima migração
  em lote; itens 2–3 migram no split do DrawingController.

---

## Estado atual (Dez/2026)

A whitelist passou de 10 para 11 itens com a inclusão de `VertexHandleDragPreview` (`vertex_handle_drag_preview.dart:19`), instanciado pelo `DrawingController` (`drawing_controller.dart:397-398`) e lido por `map_controls_overlay.dart:83` e `drawing_bottom_toolbar.dart:51`. `tool/arch_check.sh` não verifica esta whitelist; `tool/perf_baseline.sh:133-140` só avisa sobre `extends StateNotifier` (4 arquivos, 6 classes).
