# Inventário DS — sheets e bottom hosts (Trilha B1)

**Data:** 10/12/2026 · **Modo:** read-only (`rg` + `arch_check` allowlists)  
**Referência:** `PLANO_POS_SHEET_CAMADAS_MAPA.md` §4.2 **B1** · `design/sheets.md` (contrato Visuals)  
**Branch inventário:** `origin/main` @ commit da abertura do PR desta trilha

---

## 1. Objetivo

Listar **dívida visual / contrato de sheet** fora de `lib/core/ui/sheets/` para ondas **B2** (migração incremental por bounded context). Não é refonte de tema global.

---

## 2. Metodologia

```bash
# Hosts com fundo transparente no showModalBottomSheet (padrão SoloForte)
rg -l 'backgroundColor:\s*Colors\.transparent' lib --glob '*.dart'

# Callers showSoloForteSheet sem referência a SoloForteSheetVisuals no mesmo arquivo
for f in $(rg -l 'showSoloForteSheet' lib); do
  rg -q 'SoloForteSheetVisuals' "$f" || echo "$f"
done

# Opt-out explícito de skin automática
rg 'preserveMaterialDefaults:\s*true' lib

# Tokens crus fora de core/ui/sheets (deve ser 0 fora da allowlist)
rg 'SoloForteSheetSkin(Ios|Light)\.|SoloForteSheetTokens\.' lib --glob '*.dart'
```

Allowlists ratchet (`tool/sheet_*_legacy_allowlist.txt`): **vazias** em Dez/2026 — nenhum arquivo legado congelado; arquivo novo com token cru → `arch_check` falha.

Checklist histórico 32 sheets (design Azul): `.agent/CHECKLIST_SHEETS_IOS_AZUL.md` — média design ~100%; este inventário foca **hosts transparentes** e **conteúdo sem Visuals** pós-Fase 3.

---

## 3. Resumo executivo

| Métrica | Valor | Leitura |
|---|---:|---|
| `showSoloForteSheet` callers | **56** arquivos | Superfícies com wrapper canônico |
| Hosts `Colors.transparent` (fora `core/ui/sheets`) | **19** | Chrome resolvido no wrapper; conteúdo pode ignorar Visuals |
| Callers **sem** `SoloForteSheetVisuals` no arquivo | **16** | Candidatos B2 (nem todo caso é bug — ver §5) |
| Tokens crus fora `core/ui/sheets` | **0** | ✅ REGRA-SHEET-VISUALS-1 |
| `preserveMaterialDefaults: true` | **2** | Opt-out documentado (map + marketing) |
| Contraste `isIos ? … Colors.white/black` fora allowlist | **1** arquivo | P1 |

---

## 4. Achados P1 (priorizar primeira onda B2)

| ID | Arquivo | Problema | Onda sugerida |
|---|---|---|---|
| B1-P1-01 | `lib/ui/components/map/widgets/pin_position_correction_overlay.dart` | `isIos ? … : Colors.white/black` — viola **REGRA-SHEET-CONTRAST-1** | `ui/` map chrome |
| B1-P1-02 | `lib/modules/consultoria/occurrences/.../occurrence_creation_sheet_ui_helpers.dart` | Host transparente + formulário denso; validar `Visuals` em campos escuros | `consultoria/occurrences` |
| B1-P1-03 | `lib/modules/consultoria/relatorios/presentation/relatorios_page.dart` | Host transparente; creation modal aninhado (checklist marcou P0 teclado — rever Visuals no conteúdo) | `consultoria/relatorios` |
| B1-P1-04 | `lib/ui/screens/login_screen.dart` | Host transparente em sheet de login — fora do checklist Azul clássico | `ui/` auth entry |

---

## 5. Achados P2 — hosts transparentes por bounded context

Prioridade **B2** = migrar conteúdo para `SoloForteSheetVisuals.of(context)` sem tocar `sheet_tokens.dart` salvo token novo aprovado.

### `ui/` (mapa e shell)

| Arquivo | Notas |
|---|---|
| `ui/screens/map/controllers/map_sheet_controller.dart` | `preserveMaterialDefaults: true` — intencional para host mapa |
| `ui/components/map/widgets/map_mark_sheet.dart` | Host transparente |
| `ui/components/map/widgets/publication_actions_bottom_sheet.dart` | Host transparente |
| `ui/components/map/widgets/location_export_bottom_sheet.dart` | Host transparente |

### `consultoria/clients`

| Arquivo | Notas |
|---|---|
| `create_farm_sheet.dart` | 2× transparent; sem Visuals no arquivo |
| `talhao_actions_sheet.dart` | 2× transparent; sem Visuals |
| `farm_map_entry_sheet.dart` | Host transparente |
| `link_drawing_to_farm_sheet.dart` | Host transparente |
| `rename_field_sheet.dart` | Sem Visuals |
| `talhao_union_sheet.dart` | Sem Visuals |
| `client_detail_sub_widgets.dart` | Host transparente |

### `consultoria/occurrences` + `relatorios`

| Arquivo | Notas |
|---|---|
| `occurrence_detail_sheet.dart` | Host transparente |
| `occurrence_creation_sheet_ui_helpers.dart` | Host transparente |
| `occurrence_detail_report_actions.dart` | Sem Visuals |
| `relatorios_page.dart` | Sem Visuals |

### Outros módulos

| Arquivo | Módulo |
|---|---|
| `agenda_month_page.dart` | agenda |
| `marketing_case_sheet.dart` | marketing (+ `preserveMaterialDefaults`) |
| `planos_screen.dart` | planos |

---

## 6. Callers `showSoloForteSheet` sem `SoloForteSheetVisuals` (triagem)

Arquivos onde o grep **não** acha `SoloForteSheetVisuals` (podem delegar a widgets filhos ou só abrir shell):

```
lib/core/ui/sheets/soloforte_sheet.dart          # definição — ignorar
lib/modules/agenda/presentation/pages/agenda_month_page.dart
lib/modules/carteira/presentation/screens/carteira_cliente_screen.dart
lib/modules/carteira/presentation/widgets/carteira_metas_tab.dart
lib/modules/consultoria/clients/presentation/widgets/client_perfil_abordagem_sheet.dart
lib/modules/consultoria/clients/presentation/widgets/client_perfil_diagnostico_sheet.dart
lib/modules/consultoria/clients/presentation/widgets/create_farm_sheet.dart
lib/modules/consultoria/clients/presentation/widgets/rename_field_sheet.dart
lib/modules/consultoria/clients/presentation/widgets/talhao_actions_sheet.dart
lib/modules/consultoria/clients/presentation/widgets/talhao_union_sheet.dart
lib/modules/consultoria/occurrences/presentation/occurrence_detail_report_actions.dart
lib/modules/consultoria/relatorios/presentation/relatorios_page.dart
lib/modules/marketing/infra/marketing_case_reports_lookup_adapter.dart
lib/modules/ndvi/infra/ndvi_field_presenter_adapter.dart
lib/modules/produtor/presentation/plantios/producer_plantios_params_sheet.dart
lib/ui/components/shared_clients/shared_clients_section.dart
lib/ui/screens/map/widgets/map_build_orchestrator.dart
```

**Regra B2:** antes de editar, abrir o arquivo e classificar: (a) conteúdo já usa Visuals em widget filho → marcar **OK**; (b) cores hardcoded → PR de onda.

---

## 7. Ondas B2 recomendadas (baixo risco primeiro)

| Ordem | Onda | Arquivos-alvo | Gate |
|---:|---|---|---|
| 1 | Map chrome P1 | `pin_position_correction_overlay.dart` | ≤4 arquivos · `ui/components/map/` · path crítico → ok no chat |
| 2 | Clientes forms | `rename_field`, `create_farm`, `talhao_*` | `consultoria/clients` · testes existentes |
| 3 | Ocorrências + relatórios | P1-02, P1-03 | path crítico se tocar sheets core |
| 4 | Carteira / perfil cliente | `client_perfil_*`, `carteira_*` | fora path crítico mapa |
| 5 | Infra adapters | NDVI / marketing lookup sheets | só se QA visual pedir |

Cada onda: DIFF fechado · `flutter test test/regression/sheets/` · `arch_check` exit 0.

---

## 8. Documentação desatualizada (não code)

| Item | Ação |
|---|---|
| `design/sheets.md` lista 12 callers Fase 1 | Atualizar contagem para **19** transparent hosts (este doc) |
| `.agent/CHECKLIST_SHEETS_IOS_AZUL.md` linha `MapToolsBottomSheet` | Marcar **removido** (RF3 / PR histórico #272) — Trilha B3 |

---

## 9. Definition of Done B1

- [x] Inventário P1/P2 commitado (`docs/04_AUDITORIAS/`)
- [ ] Primeira onda B2 aberta (supervisor brief + executor)
- [ ] Allowlists permanecem vazias (ratchet)

Próximo passo sugerido pelo plano: onda **1** (contraste overlay pin) ou **A1** copy cruzada no card offline citando `docs/01_BASELINE/MAPA_OFFLINE_AREA_VS_FAZENDA.md`.