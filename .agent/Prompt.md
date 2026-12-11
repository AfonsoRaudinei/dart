# Prompts do agente — regras gerais + Coluna direita do mapa

## REGRA-ENTREGA-1 — Toda correção precisa chegar na `main` (no app)

> Vale para **qualquer** prompt executado neste repositório (bug fix, feature, doc, ajuste
> de layout), não só para o tema abaixo. Fonte da verdade: `AGENTS.md` (raiz) e
> `.agent/AGENT_REGRAS.md`.

**Nunca** considerar uma tarefa concluída com o código parado numa branch de feature
(`cursor/...`). Commit + push numa branch é só o meio do caminho — a correção **só está
no aplicativo** depois do merge na `main` remota.

Checklist obrigatório antes de encerrar QUALQUER resposta que tenha alterado código:

```bash
# 1) validar
./tool/arch_check.sh && flutter analyze lib/ && flutter test

# 2) commit por arquivo + push da branch (executor)
git push -u origin <branch>

# 3) supervisor: PR + revisor + auto-merge rebase (nunca push em main)
gh pr merge --auto --rebase

# 4) encerramento honesto — mergedAt ou "pendente de CI", nunca fingir entrega
gh pr view <n> --json state,mergedAt,mergeStateStatus,autoMergeRequest,url
```

Se não houver `mergedAt`, a tarefa **não está pronta**. Texto obrigatório se o auto-merge estiver armado: `auto-merge armado, pendente de CI — ainda não está na main`.

Trilha restore (hydrate + sync + IPA): `.agent/CHECKLIST_RESTORE_REINSTALL.md` · `docs/PRD_RESTORE_REINSTALL_IPA.md`. Não marcar 100% só com SQL no Git, IPA no disco ou tela Sincronizando. Live 0 = F2/F3 não fechados.

---

# Prompt — Coluna direita do mapa (REGRA-MAP-CHROME-1)

## Status IPA / contrato atual

| IPA / era | Travamento inset | Coluna |
|---|---|---|
| **208** | ❌ | `mapSheetChromeInsetProvider` |
| **209** | ✅ | spacing 12px errado |
| **210–221+** | ✅ | layers + check-in (gap 16); botão `+` **removido** do overlay (`bae1943`) |

## Verdade visual (contrato atual)

Coluna fixa na direita, de cima para baixo:

1. Camadas (layers) — abre ferramentas do mapa
2. Check-in (oculto no modo produtor / desenho)
3. SmartButton ☰ (AppShell — não mover)

```
bottom coluna = kMapActionColumnBottomInset + safeBottom
  (= kFabSafeArea 76 + kMapActionColumnSpacingAboveFab 16 + safeBottom)
gap camadas ↔ check-in = kMapActionColumnSpacingAboveCheckIn (16)
draw compensation = kMapActionColumnDrawModeCompensation (60 = 16 + 44)
clearance check-in ↔ FAB = kFabContentClearance (4) + kMapActionColumnSpacingAboveFab (16) = 20
```

**Proibido:** `mapSheetChromeInsetProvider` em `map_controls_overlay.dart`.  
**Proibido:** remontar `MapActionFabMenu` / `map_control_actions_btn` na coluna sem ADR.  
**Proibido:** lupa **Ir para local** na coluna (`map_control_go_to_local_btn`, `onOpenGoToLocal`, `SFIcons.search` entre lápis e check-in). Produto desde IPA 345; voltou no RF1 (dez/2026) e foi cortado de novo. Sheets/handler (`map_go_to_local_sheet`, `MapGoToLocalHandler`) podem existir no código **sem** entrada no chrome — não reintroduzir botão na coluna sem ADR + aprovação explícita.

> **Anti-regressão (dez/2026):** o teste de overlay foi invertido no PR RF1 para **exigir** a lupa — o Regression Shield deixou de pegar o retorno. Correção: `findsNothing` no widget + `grep` no fonte do overlay + `arch_check` REGRA-MAP-CHROME-1 (BUG-012).

## Blindagem de teste (fechada)

- [x] Integração overlay + âncora FAB (`safeBottom` real, clearance 4)
- [x] BUG-009 widget (longPress label + Element estável do SmartButton)
- [x] BUG-012 — sem `map_control_go_to_local_btn` / `onOpenGoToLocal` no overlay (fonte + widget)
- [x] Modo produtor (`showCheckInAction: false`)

## Validação

```bash
flutter test test/regression/map/controls_overlay_regression_test.dart
./tool/arch_check.sh
```

## MacBook

`git pull origin main` → hot restart ou IPA novo (hot restart não basta se binário antigo).

---

# Prompt — SheetSkin iOS / REGRA-SHEET-BLAST-1 (IPA 210)

## Status IPA 210

| IPA | Conteúdo principal | Regressão conhecida |
|---|---|---|
| **209** | `ddf7f56` — chrome travado, spacing 12px | coluna ~26px abaixo do layout |
| **210** | `78d32f2` — gaps + SheetSkin Fase 2 | Relatórios/Marketing/Agenda ilegíveis (chrome prata + texto branco) |

**Causa:** commit `6c0b3ae` — `Colors.transparent` passou a resolver para fundo prata iOS. Relatórios **não** teve commit no delta 209→210.

**Doc completo:** `.agent/AUDITORIA_REGRESSAO_IPA210.md`

## Antes de tocar `core/ui/sheets/`

```bash
rg -l showSoloForteSheet lib/
rg -l 'backgroundColor: Colors.transparent' lib/
flutter test test/regression/sheets/soloforte_sheet_contract_test.dart
./tool/arch_check.sh
```

**Proibido:** inverter contrato `transparent` / `preserveMaterialDefaults` sem atualizar callers afetados.
