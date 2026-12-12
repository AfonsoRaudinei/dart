# AUDITORIA — Sheet de Camadas (PRD RF1–RF4) · Trilha 0

**Data:** 10/12/2026 (America/Araguaina)  
**Modo:** somente leitura · evidence-only · sem alteração de código nesta auditoria  
**Referência:** `docs/02_ARQUITETURA_ATIVA/PLANO_POS_SHEET_CAMADAS_MAPA.md` §2.2  
**Autor:** Supervisor (checklist 100 pts)

---

## 1. Escopo e método

| Campo | Valor |
|---|---|
| RFs auditados | RF1 Ir para local · RF2 basemap chrome · RF3 toque/long-press camadas · RF4 offline |
| Snapshot **main** | `cbe34588` — RF2/RF3/RF4; **RF1 ausente** (`map_control_go_to_local_btn` = 0 ocorrências) |
| Snapshot **RF1** | Branch `cursor/map-ir-para-local-0625` @ `216d9351` · PR [#817](https://github.com/AfonsoRaudinei/dart/pull/817) (auto-merge rebase armado; CI em fila na data da auditoria) |
| Comandos locais | `./tool/arch_check.sh` exit 0 · `flutter analyze lib/ui/screens/map lib/ui/components/map` sem issues · suite Trilha 0 (50 testes) verde no snapshot RF1 |
| Revisor PR #817 | DIFF sem P0/P1 (Grok 4.7 medium) |

**Nota:** O checklist técnico abaixo foi provado no snapshot que contém o PRD completo (branch RF1). O **Definition of Done da Trilha 0** no plano exige ainda **RF1 em `origin/main`** + este artefato commitado.

---

## 2. Checklist 100 pontos

| # | Item | Pts | Nota | Evidência |
|---:|---|---:|---:|---|
| 1 | Ir para município/coordenada **fora** do sheet Camadas | **15/15** | Código no PR #817 | `lib/ui/components/map/map_go_to_local_sheet.dart` · `MapGoToLocalHandler` (`prepareExplicitGoToLocalCamera` desarma follow GPS) · key `map_control_go_to_local_btn` em `map_controls_overlay.dart` · `map_layers_sheet_test`: *não exibe fluxo ir para local* · `map_go_to_local_sheet_test` + `map_go_to_local_handler_test` |
| 2 | Basemap no topo direito, ciclo 3 temas | **15/15** | Em **main** + RF1 | `map_control_basemap_toggle_btn` · `test/ui/components/map/map_basemap_chrome_test.dart` (verde/azul/preto via `activeLayerProvider`) |
| 3 | Toque camadas → desenho; sem aba “Visualização” no sheet | **20/20** | Em **main** + RF1 | `MapSheetController.toggleDrawMode` — `map_sheet_controller_toggle_test.dart` · sem strings “Visualização” em `lib/ui/.../layer*` · regressão overlay: `layers FAB não dispara onOpenMapTools durante editing` |
| 4 | Long-press → sheet offline; CTA **Baixar área** intacto | **25/25** | RF4 preservado | `onLongPressMapTools` no overlay · `LayersSheet` + `MapOfflineStatusCard` · `map_layers_sheet_test`: CTA *Baixar área* visível e dispara callback · *destaca status offline* |
| 5 | `arch_check.sh` + analyze escopo map UI | **15/15** | Executado local | `arch_check` aprovado (1 WARN TEST-CLOCK allowlist) · analyze `lib/ui/screens/map` + `lib/ui/components/map`: *No issues found* |
| 6 | Sem `MapToolsBottomSheet` / seletor de camada no sheet | **10/10** | Limpeza histórica | `rg MapToolsBottomSheet lib/` → **0** · `controls_overlay_regression_test`: orchestrator não referencia `MapToolsBottomSheet` |

### Total

**100 / 100** (threshold plano: ≥ 90)

---

## 3. Gate Trilha 0 (plano §7)

| Critério | Status |
|---|---|
| Score ≥ 90 | ✅ 100 |
| Zero P0/P1 no DIFF RF1 | ✅ (revisor) |
| RF1 em `origin/main` | ❌ pendente merge #817 |
| Artefato `AUDITORIA_SHEET_CAMADAS_*.md` | ✅ este arquivo |

**Trilha 0 — pronto para encerrar produto:** após `mergedAt` do #817 e commit deste doc na `main`.

---

## 4. Achados fora do score (não bloqueiam RF)

| Sev | Item | Ação sugerida |
|---|---|---|
| P2 | `map_controls_overlay.dart` com **898** linhas (teto arch 900) | Extrair `_MapActionButton` em PR pequeno (já citado na revisão #817) |
| Ops | GitHub Actions com jobs **queued** prolongado (vários PRs Dez/2026) | Monitorar fila; auto-merge #817 dispara após *Verificação de Fronteiras Arquiteturais* verde |
| Doc | `design/sheets.md` / checklist iOS ainda citam `MapToolsBottomSheet` como referência histórica | Trilha B1 — inventário DS; não confundir com código ativo |

---

## 5. Suite de testes executada (evidência reproduzível)

```bash
flutter test \
  test/ui/components/map/map_go_to_local_sheet_test.dart \
  test/ui/screens/map/handlers/map_go_to_local_handler_test.dart \
  test/ui/components/map/map_basemap_chrome_test.dart \
  test/ui/screens/map/map_sheet_controller_toggle_test.dart \
  test/ui/components/map/map_layers_sheet_test.dart \
  test/regression/map/controls_overlay_regression_test.dart

./tool/arch_check.sh
flutter analyze lib/ui/screens/map lib/ui/components/map
```

Resultado: **50/50** testes · arch_check **aprovado** · analyze **limpo**.

---

## 6. Gate 0 offline (sanidade, não pontuado)

Confirmado alinhamento com o plano §3.1:

- **Área visível:** `private_map_screen` / `LayersSheet` · CTA *Baixar área* (testado).
- **Por fazenda:** permanece em `farm_map_download.dart` (consultoria) — **não** fundido nesta trilha.

---

## 7. Próximo passo

1. Concluir merge **#817** quando CI liberar (auto-merge rebase já armado).
2. Merge deste documento (ou cherry-pick para `main` pós-RF1).
3. Iniciar **Trilha A2** (doc offline) ou **B1** (inventário DS) conforme `PLANO_POS_SHEET_CAMADAS_MAPA.md` §8.