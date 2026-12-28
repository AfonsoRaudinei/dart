# SoloForte — Regras de Enforcement Arquitetural

**Versão:** v1.1  
**Script:** `tool/arch_check.sh`  
**CI:** `.github/workflows/architecture.yml`  
**Status:** ATIVO — AUTOMÁTICO  

---

## Visão Geral

O enforcement arquitetural do SoloForte é **automático e bloqueante**.  
Toda violação detectada pelo `arch_check.sh` bloqueia o PR antes do merge.

Não existe manual override. Não existe exceção temporária sem ADR.

---

## REGRA 1 — Core Isolado

**Fundamento:** `core/` é infraestrutura pura. Conhecer módulos de negócio cria acoplamento descendente.

```
lib/core/** → NÃO PODE importar lib/modules/**
```

**Exceção documentada (ADR implícito — Seção 3 da Baseline):**
- `lib/core/router/app_router.dart` → ponto de composição oficial de rotas.  
  É o **único** arquivo de `core/` autorizado a conhecer módulos.

**Verificação automática:**
```bash
grep -rn "import.*modules/" lib/core/ --include="*.dart" \
  | grep -v "lib/core/router/app_router\.dart" \
  | grep -v "^\s*//"
```

---

## REGRA 2 — Bloqueio de Acoplamento Lateral

**Fundamento:** Módulos de domínio não devem criar dependências cruzadas não declaradas.

| Direção | Status | Motivo |
|---|---|---|
| `drawing → consultoria` | ❌ PROIBIDO | Domínios independentes |
| `agenda → consultoria` | ❌ PROIBIDO | Domínios independentes |
| `consultoria → drawing` | ❌ PROIBIDO | Domínios independentes |
| `visitas → consultoria` | ❌ PROIBIDO | ADR-023 — acesso via `core/contracts/` |
| `visitas → drawing` | ❌ PROIBIDO | ADR-023 — domínios independentes |
| `visitas → agenda/presentation` | ❌ PROIBIDO | ADR-023 — acesso via `core/contracts/` |

**Solução para `drawing × consultoria`:**  
`ClientsRepositoryAdapter` em `drawing/infra/` serve como única ponte autorizada, sem violar direções proibidas.

**Solução para `visitas × consultoria/drawing/agenda`:**  
Contratos em `core/contracts/` (ex: `IVisitSessionLookup`) são a única ponte autorizada.  
Dívidas ativas DT-023-3 e DT-023-4 têm exceção temporária — serão removidas no ADR-024.

**Verificação automática:**
```bash
grep -rn "import.*modules/consultoria" lib/modules/drawing/ --include="*.dart"
grep -rn "import.*modules/consultoria" lib/modules/agenda/ --include="*.dart"
grep -rn "import.*modules/drawing" lib/modules/consultoria/ --include="*.dart"
# REGRA-VISITAS-1 (ADR-023) — exceções DT-023-3, DT-023-4 autorizadas:
grep -rn "import.*modules/consultoria" lib/modules/visitas/ --include="*.dart" \
  | grep -v "visit_controller\.dart" | grep -v "geofence_controller\.dart"
# REGRA-VISITAS-2 (ADR-023):
grep -rn "import.*modules/drawing" lib/modules/visitas/ --include="*.dart"
# REGRA-VISITAS-3 (ADR-023) — exceção DT-023-3 autorizada:
grep -rn "import.*modules/agenda.*presentation" lib/modules/visitas/ --include="*.dart" \
  | grep -v "visit_controller\.dart"
```

**Exceções autorizadas (dívidas técnicas ativas — ADR-023 §9):**

| Arquivo | Dívida | Aguarda |
|---|---|---|
| `visit_controller.dart` | DT-023-3 | ADR-024 (`IOccurrenceRepository`, `IReportRepository`) |
| `geofence_controller.dart` | DT-023-4 | ADR-024 (expansão `IFieldLookup` + geometry) |

---

## REGRA-MODULE-IMPORT-1 — Catraca de imports entre módulos

**Fundamento:** a REGRA 2 só cobre algumas direções. A catraca cobre todas e congela o que já existe.

```
lib/modules/A/** → NÃO PODE ganhar import/export novo de lib/modules/B/** (A ≠ B)
```

- Vale para `package:soloforte_app/...` e caminho relativo, inclusive `export`, import condicional e metadata Dart antes da diretiva.
- Ignora `*.g.dart` e `*.freezed.dart`.
- Dívida existente: `tool/module_import_legacy_allowlist.txt`, uma linha `arquivo -> alvo`.
- O script exige igualdade entre código e allowlist: import no código sem linha falha; linha sem o import no código também falha (apague a linha no mesmo PR).
- O crescimento da lista é barrado na revisão do PR (mesmo modelo da REGRA-ICON-1).
- Import novo não entra na lista; a saída é contrato em `core/contracts/` + ADR.

**Verificação automática:** `tool/module_import_ratchet_check.sh`, chamada pelo `arch_check.sh`.  
**Teste:** `test/tool/module_import_ratchet_script_test.dart`

---

## REGRA 3 — Limite de Crescimento Estrutural

**Fundamento:** Arquivos grandes concentram responsabilidades e dificultam manutenção.

```
Novos arquivos Dart: máximo 900 linhas
```

**Arquivos legados monitorados (WARN — não bloqueante):**
4 arquivos históricos >900 linhas estão marcados como `WARN` e monitorados.  
Nenhum novo arquivo pode ultrapassar o limite.

**Verificação automática:**
```bash
find lib/ -name "*.dart" -newer .baseline_marker | xargs wc -l | awk '$1 > 900'
```

---

## REGRA-NDVI — Blindagem modulo NDVI (ADR-042)

**Fundamento:** NDVI depende de lookup encadeado registrado em `main.dart`, fronteira
sem import direto de `consultoria/` ou `drawing/`, e suite de regressao fixa.

| Invariant | Verificacao |
|---|---|
| `ChainedFieldLookup` em `main.dart` | grep bloqueante |
| `ndvi/` nao importa `consultoria/` nem `drawing/` | REGRA 2 lateral |
| Artefatos obrigatorios presentes | `chained_field_lookup`, `ndvi_cache_policy`, `ndvi_image_utils` |
| Suite regressao presente | fases 1–3 + `ndvi_fetch_contract_test` |
| `ndvi_providers` usa `iFieldLookupProvider` | grep bloqueante |

**CI adicional:** job `ndvi-regression` em `.github/workflows/architecture.yml`.

```bash
flutter test test/modules/ndvi/ test/supabase/ndvi_fetch_contract_test.dart
```

---

## Como Executar Localmente

```bash
# Na raiz do projeto:
chmod +x tool/arch_check.sh
./tool/arch_check.sh

# Saída esperada:
# Exit 0 → arquitetura conforme
# Exit 1 → violação detectada
```

---

## Como Adicionar Nova Regra

1. Criar ADR em `02_ARQUITETURA_ATIVA/` documentando a decisão
2. Implementar verificação em `tool/arch_check.sh`
3. Atualizar este documento
4. Atualizar `01_BASELINE/ARCH_BASELINE_v1.1_SCORE_90.md` — Seção 3

---

## Violações e Consequências

| Regra | Severidade | Consequência |
|---|---|---|
| REGRA 1 | CRÍTICA | PR bloqueado automaticamente |
| REGRA 2 | CRÍTICA | PR bloqueado automaticamente |
| REGRA 3 | ALERTA | Aviso em PR — revisão manual obrigatória |
| REGRA-MODULE-IMPORT-1 | CRÍTICA | PR bloqueado — import novo entre módulos ou allowlist obsoleta |
| REGRA-NDVI | CRÍTICA | PR bloqueado + job `ndvi-regression` |
| REGRA-MAP-CHROME-1 | CRÍTICA | PR bloqueado — coluna direita sem `mapSheetChromeInsetProvider` |
| REGRA-SHEET-BLAST-1 | ALERTA | Teste de contrato obrigatório ao alterar `core/ui/sheets/` |

---

## REGRA-MAP-CHROME-1 — Coluna direita do mapa

**Fundamento:** a coluna (**lápis/camadas → check-in**) não reage ao detent do bottom sheet. Sem botão `+` na coluna; sem lupa **Ir para local** (BUG-012, dez/2026).

```
lib/ui/components/map/widgets/map_controls_overlay.dart
  → kMapActionColumnBottomInset + safeBottom
  → PROIBIDO: mapSheetChromeInsetProvider
  → PROIBIDO: map_control_go_to_local_btn, onOpenGoToLocal, label Ir para local na coluna
```

**Verificação automática:** `tool/arch_check.sh` (grep `map_control_go_to_local_btn` no overlay + shield BUG-012 no teste)  
**Teste de regressão:** `test/regression/map/controls_overlay_regression_test.dart` (grupo BUG-012)

---

## REGRA-SHEET-BLAST-1 — Contrato de sheets compartilhados (IPA 210)

**Fundamento:** mudança em `core/ui/sheets/` é transversal — afeta consultoria, marketing, agenda, carteira, map, drawing, planos.

Incidente IPA 210: Relatórios quebrou sem commit em `relatorios/` porque Fase 2 inverteu o contrato de `Colors.transparent`.

**Verificação:**
- `lib/core/ui/sheets/soloforte_sheet.dart` expõe `resolveSoloForteSheetBackgroundColor`
- `test/regression/sheets/soloforte_sheet_contract_test.dart` presente

**Doc:** `.agent/AUDITORIA_REGRESSAO_IPA210.md` · `design/sheets.md`

---

*Referência: `tool/arch_check.sh` · `01_BASELINE/ARCH_BASELINE_v1.1_SCORE_90.md` — Seções 3 e 5*
