# Plano pós–sheet de Camadas (offline, tema/DS, módulos)

**Data:** Dez/2026 · **Status:** PROPOSTA ATIVA  
**Relacionado:** PRD *Simplificação do Sheet de Camadas do Mapa* (RF1–RF4) · política Map-First 4A (`AGENTS.md`)  
**Não substitui:** ADRs, `design/sheets.md`, `docs/01_BASELINE/FILOSOFIA_MARCA.md`

---

## 1. Objetivo deste documento

Fechar o **PRD Camadas** com auditoria e registrar **trilhas separadas** para o que ficou **fora de escopo** do PRD, sem misturar entregas:

| Tema | Relação com PRD Camadas |
|---|---|
| Download **área visível** vs **por fazenda** | Congelado no Gate 0 — **dois produtos**, não unificar backend no mesmo PR |
| **Tema / Design System** | Proibido alterar no PRD — melhorias **incrementais** com gate próprio |
| **Módulos novos** | Proibido no PRD — só com **ADR + bounded context** |

---

## 2. Trilha 0 — Encerrar PRD Camadas (obrigatória)

### 2.1 Estado (Dez/2026)

| RF | Status | Evidência |
|---|---|---|
| RF1 Ir para local | PR aberto / merge pendente | `map_go_to_local_sheet.dart` · `MapGoToLocalHandler` · [#817](https://github.com/AfonsoRaudinei/dart/pull/817) |
| RF2 Satélite/Mapa no chrome | **Entregue** (`main`) | `map_control_basemap_toggle_btn` · `map_basemap_chrome_test.dart` |
| RF3 Ícone → Desenho direto | **Entregue** (`main`) | toque → `toggleDrawMode` · long-press → `LayersSheet` só offline |
| RF4 Sem regressão offline | Manter em todo PR da trilha 0 | `map_layers_sheet_test.dart` · `MapOfflineStatusCard` |

### 2.2 Passo final — Auditoria read-only (100 pts)

**Modo:** somente leitura · **evidence-only** · sem refatoração oportunista.

**Checklist sugerido (pesos indicativos):**

| # | Item | Pts | Como provar |
|---|---|---:|---|
| 1 | Ir para município/coordenada fora do sheet Camadas | 15 | Manual + testes handler/sheet |
| 2 | Basemap no topo direito, 3 temas | 15 | `map_basemap_chrome_test.dart` |
| 3 | Toque camadas = desenho, sem aba Visualização | 20 | `map_sheet_controller_toggle_test.dart` + regressão overlay |
| 4 | Long-press = offline only, CTA Baixar área intacto | 25 | `map_layers_sheet_test.dart` + smoke manual |
| 5 | `arch_check.sh` + analyze escopo `lib/ui/.../map/` | 15 | CI |
| 6 | Nenhum `MapToolsBottomSheet` / seletor camada no sheet | 10 | `controls_overlay_regression_test.dart` |

**Gate:** score ≥ 90 e zero P0/P1 em revisão DIFF do PR RF1 + snapshot `main` pós-merge.

**Artefato de saída:** `docs/05_HISTORICO/AUDITORIA_SHEET_CAMADAS_YYYY-MM-DD.md` (preenchido na auditoria).

**Executor:** supervisor agenda; executor só se achados virarem fix (PRs pequenos, fora de path crítico quando possível).

---

## 3. Trilha A — Mapa offline (fazenda × área visível)

### 3.1 Verdades de produto (Gate 0 — imutáveis sem ADR)

1. **Área visível** (`Baixar área`): bbox do viewport · camada **Mapa** no cache · funciona **sem** fazenda/talhão cadastrado · **Atualizar área** é exclusivo deste fluxo.  
   Código: `private_map_screen._downloadOfflineArea` · `OfflineTileCacheService` · long-press → `LayersSheet`.

2. **Por fazenda**: bbox dos talhões + padding · download tipicamente **só satélite** da fazenda · entrada na **ficha do cliente/fazenda** (consultoria).  
   Código: `farm_map_download.dart` · `FarmMapDownloadController` · `buildFarmMapDownloadPlan`.

3. **Não objetivo da Trilha A:** unificar os dois em um único job de tiles, um único bbox ou um único botão que faça as duas coisas.

### 3.2 O que *pode* ser planejado (UX e clareza, sem mudar contrato de cache)

| Iniciativa | Escopo | Módulo | Gate |
|---|---|---|---|
| **A1** Copy e links cruzados | No card offline: uma linha “Satélite da fazenda? Abra o cliente → fazenda → Baixar mapa” (deep link se já existir rota) | `ui/` + `consultoria/` (só strings/navegação) | Baixo risco · revisor · sem schema |
| **A2** Documentação de campo | Seção curta em doc de produto / onboarding interno: quando usar área vs fazenda | `docs/` | N/A |
| **A3** Métricas leves | Log/analytics (se já houver padrão) `offline_download_area` vs `offline_download_farm` | `core/` só se padrão existir | Pedir ok se tocar `core/state` |
| **A4** Política de satélite desatualizado | Já citado em `docs/04_AUDITORIAS/` — **épico separado** (refresh Cerrado/INPE), não misturar com sheet | `ui/` + `core/services/` | ADR ou doc de arquitetura ativa |

**Sequência recomendada:** Trilha 0 merge RF1 → A2 → A1 (opcional) → A4 só com ADR.

**Proibido sem ADR novo:** alterar `maxTileDownloadCount`, camadas baixadas por fazenda, schema SQLite de cache, ou fundir os dois fluxos num provider global.

---

## 4. Trilha B — Tema e Design System

### 4.1 Política (já vigente)

- `AGENTS.md`: não alterar tema global, tokens centrais nem `smart_button.dart` sem **aprovação explícita**.
- Consumo de sheets: `SoloForteSheetVisuals.of(context)` — ver `design/sheets.md` e REGRA-SHEET-VISUALS-1.

### 4.2 Plano incremental (não é “refonte DS”)

| Fase | Foco | Entrada | Saída |
|---|---|---|---|
| **B1 Inventário** | Telas que ainda usam token cru / `Colors.white` fora de `core/ui/sheets/` | `rg` com allowlists em `tool/sheet_*_legacy_allowlist.txt` | Lista P1/P2 por tela |
| **B2 Ondas por superfície** | Uma onda = um bounded context (ex.: `consultoria/clients`, `carteira`) | IPA-style, como 301/347 | PR pequeno + `arch_check` |
| **B3 Azul iOS** | Fechar checklist `.agent/CHECKLIST_SHEETS_IOS_AZUL.md` itens P1 restantes | QA visual | Marcar itens no checklist |
| **B4 Regressão** | Qualquer PR que toque sheet | `test/regression/sheets/` + IPA210 | Verde |

**Gate por PR:** DIFF ≤ ~8 arquivos · sem mudar `PremiumThemeAware` global sem ok · path `core/ui/sheets/` = **crítico** (ok no chat antes de auto-merge).

**Não planejado aqui:** novo tema, rebrand, troca de fonte global, migração 4B `ui/` → `modules/map/`.

---

## 5. Trilha C — Novos módulos e alteração estrutural

### 5.1 Quando usar

- Novo bounded context em `lib/modules/<nome>/`
- Novo contrato em `lib/core/contracts/`
- Schema SQLite `version:` sobe
- Nova rota em `app_router.dart` (exceto exceções já documentadas)

### 5.2 Pipeline obrigatório

```
Ideia → ADR em docs/02_ARQUITETURA_ATIVA/ADR-NNN-*.md
     → Atualizar AGENTS.md (tabela bounded contexts / schema se v62+)
     → Chat: @MÓDULO: ALTERACAO_ESTRUTURAL
     → Brief fechado (supervisor) → executor → revisor DIFF
     → PR + gate path crítico se map/DB/sheets
```

### 5.3 Fila sugerida (exemplos — não compromisso)

Priorizar só o que o negócio abrir; **não** derivar do PRD Camadas:

| Candidato | Pré-requisito | Nota |
|---|---|---|
| Épico satélite / cache (A4) | ADR + auditoria DIAGNOSTICO_SATELITE | Transversal `ui/` + serviços |
| Expansão `estoque/` | ADR-067 já ativo | Evolução dentro do módulo |
| Qualquer “módulo mapa” novo | Política **4A** | UI no `lib/ui/`, não `modules/map/` host |

---

## 6. Cronologia recomendada (técnica, não calendário)

```mermaid
flowchart LR
  T0[Trilha 0: merge RF1 + auditoria 100pts]
  T0 --> T1[Trilha A2 doc offline]
  T0 --> T2[Trilha B1 inventário DS]
  T1 --> A1[A1 copy cruzada opcional]
  T2 --> B2[B2 ondas por módulo UI]
  A4[A4 satélite/cache ADR]
  B2 -.-> A4
```

Ordem **rígida** só na Trilha 0 (RF1 antes da auditoria final). Trilhas A, B e C podem correr em paralelo com **PRs separados** e briefs fechados.

---

## 7. Definition of Done por trilha

| Trilha | Pronto quando |
|---|---|
| **0** | RF1 em `origin/main` · auditoria ≥ 90 pts · artefato histórico commitado |
| **A** | Iniciativa A*n* entregue sem violar Gate 0 · testes offline/farm existentes verdes |
| **B** | Onda fechada com checklist atualizado · sem regressão sheets |
| **C** | ADR merged · `AGENTS.md` alinhado · schema/ contrato documentados |

---

## 8. Próximo passo imediato (ação)

1. **Merge** PR #817 (RF1) após ok path crítico map chrome.  
2. **Rodar** auditoria Trilha 0 (read-only) e gravar `docs/05_HISTORICO/AUDITORIA_SHEET_CAMADAS_*.md`.  
3. **Escolher** uma trilha A/B/C para o próximo épico (recomendação: **A2** doc + **B1** inventário — baixo risco).

---

## 9. Referências

| Documento | Uso |
|---|---|
| PRD Camadas (upload / produto) | RF1–RF4, fora de escopo |
| `lib/ui/AGENTS.md` | Chrome mapa, sheets |
| `design/sheets.md` | Contrato visual |
| `docs/04_AUDITORIAS/DIAGNOSTICO_SATELITE_CERRADO.md` | Contexto A4 |
| `lib/modules/consultoria/clients/presentation/farm_map_download.dart` | Download fazenda |
| `lib/ui/screens/private_map_screen.dart` (`_downloadOfflineArea`) | Download área |