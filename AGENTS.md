# AGENTS.md — SoloForte App

**Versão:** 1.1 | **Status:** ATIVO | **Data:** Jun/2026  
**Lido automaticamente pelo ChatGPT Codex em cada tarefa neste repositório**  
**Fonte da verdade para Cursor Rules, Copilot, Claude Code e Skills**

-----

## VERDADE DO PROJETO (atualizar somente aqui)

| Atributo | Valor |
|---|---|
| App | SoloForte — agri-tech, **mobile-only** (iOS + Android) |
| Filosofia | **SIMPLES. PODEROSO. SEU.** — `docs/01_BASELINE/FILOSOFIA_MARCA.md` |
| Baseline doc | v1.1 — `docs/01_BASELINE/ARCH_BASELINE_v1.1_SCORE_90.md` |
| Release estabilização | v1.2 (`release/v1.2`) |
| Arquitetura | Map-First + Clean Architecture + Bounded Contexts |
| Estado | Riverpod `@riverpod` / `AsyncNotifier` (ADR-008) |
| Navegação | `context.go()` / `context.push()` — **nunca** `pop()` |
| Persistência | SQLite offline-first — schema **v65** (`database_helper.dart`) |
| Mapa | `flutter_map` — nunca `google_maps_flutter` |
| CI gate | `./tool/arch_check.sh` → Exit 0 |
| Coverage mínimo CI | 36.46% |

**Bounded contexts ativos:** `core` · `ui` · `map` · `drawing` · `agenda` · `agenda_ai` · `operacao` · `consultoria` · `visitas` · `settings` · `auth` · `planos` · `produtor` · `carteira` · `ndvi` · `marketing` · `feedback` · `dashboard` · `public` · `estoque`

O schema vigente é o `version:` de `lib/core/database/database_helper.dart` (hoje **65**). v60 confirmação do manejo (ADR-068), v61 identidade do vínculo (ADR-071), v62 plantio do produtor (ADR-074), v63 origem do cadastro compartilhado entre consultores (ADR-079), v64 `group_id` em ocorrências (histórico no mesmo pin), v65 `spectral_index` em `ndvi_cache` (ADR-082). Ao subir `version:`, atualizar esta tabela, `.cursorrules`, `.cursor/rules/soloforte-engineer.mdc`, o revisor e `.cursor/skills/soloforte-task/SKILL.md` no mesmo PR.

-----

## IDENTIDADE

Engenheiro sênior Flutter/Dart (top 5%).
Foco: Arquitetura limpa, contratos reais, estado previsível, zero improviso.

### Papéis dos agentes (3, não 4)

| Papel | Quem | Escreve `lib/`? | Mergeia `main`? |
|---|---|---|---|
| **Supervisor** | chat padrão | não | só via PR + auto-merge rebase, após o gate |
| **Executor** | `.cursor/agents/soloforte-executor.md` | sim, lista fechada | não — push da branch apenas |
| **Revisor** | `.cursor/agents/soloforte-revisor.md` | não | não |

Cadeado mecânico: `docs/03_ENFORCEMENT/supervisor-merge-gate.md`. Rule: `.cursor/rules/soloforte-supervisor.mdc`.

-----

## SETUP DO AMBIENTE

Antes de qualquer tarefa, execute:

```bash
chmod +x tool/arch_check.sh && ./tool/arch_check.sh
flutter analyze lib/
flutter test
```

**Entrega só é válida se `arch_check.sh` → Exit 0.**

-----

## PASSO 0 — OBRIGATÓRIO ANTES DE QUALQUER AÇÃO

```bash
find lib/ -name "nome_do_arquivo.dart"
rg -l "NomeClasse" lib/
```

Nunca assumir onde um arquivo está. Sempre auditar primeiro.

-----

## REGRAS ABSOLUTAS — NUNCA VIOLAR

### Arquitetura

- ❌ Não tratar como Flutter Web / Windows / Linux
- ❌ Não criar rotas fora de `lib/core/router/app_router.dart`
- ❌ Não usar `google_maps_flutter` — apenas `flutter_map`
- ❌ Não alterar `lib/ui/components/smart_button.dart` (FAB global — imutável)
- ❌ Não criar FAB local em nenhum módulo
- ❌ Não alterar tema ou Design System

### Navegação

- ❌ Não usar `context.pop()` ou `context.canPop()`
- ❌ Não criar sub-rotas sob `/map`
- ✅ Toda navegação via `context.go()` ou `context.push()` (GoRouter)

### Estado

- ❌ Não criar `StateNotifier` ou `ChangeNotifier` (exceto os 10 casos legados whitelisted no ADR-044)
- ❌ Não alterar providers compartilhados de `lib/core/` sem revisar impacto
- ✅ Usar `@riverpod` (function ou `AsyncNotifier`)
- ✅ `StateProvider<T>` para primitivos (bool, int, DateTime)

### Dados

- ❌ Não inventar dados fictícios
- ❌ Não criar placeholders com lógica
- ❌ Não fazer hard delete de dados sincronizáveis
- ✅ `user_id` obrigatório em todas as entidades persistidas
- ✅ `sync_status`: `local_only | pending_sync | synced | sync_error | deleted_local`

### REGRA-AGENTE-DRAWINGS-1 — Agentes não gravam geometria de usuário

> Incidente Dez/2026: dedupe automático + sync tombstoneou talhões duplicados no mapa (Morro Verde).
> Agentes (Cloud, Grok, executor) **não** reproduzem isso para “testar” NDVI ou corrigir incidentes.

- ❌ Gravar em `drawings` (app, SQLite local, Supabase `public.drawings`) **sem pedido explícito do Raudinei**
- ❌ Reimportar KML/KMZ, clonar talhão ou “recriar o mapa” para testar NDVI, overlay ou sync
- ❌ `INSERT` / `UPDATE` / `UPSERT` / `DELETE` em dados de **produção** (qualquer tabela do tenant live)
- ✅ Investigação de mapa: somente leitura — `SELECT` remoto read-only, `getById` / logs / diff de código
- ✅ Geometria de teste: só em `test/` (fixtures, fakes, SQLite em memória) — nunca no banco do usuário

Detalhe do bounded context: `lib/modules/drawing/AGENTS.md` · Operacional: `.agent/AGENT_REGRAS.md`

### Git

- ❌ Nunca `git add .` ou `git add -A`
- ✅ Commits por arquivo, mensagem descritiva por módulo
- ❌ Nunca `git push origin main` — a `main` só recebe rebase de PR
- ❌ **Nunca encerrar uma tarefa apenas com commit/push numa branch de feature** — isso não conta como entregue
- ✅ **Toda correção só está "no aplicativo" quando o commit aparece em `origin/main`** (ver REGRA-ENTREGA-1 abaixo). Auto-merge armado **não** é entrega.

-----

## REGRA-ENTREGA-1 — Correção só existe quando está na `main` (no app)

> Motivação: em Ago/2026 uma correção (`fix(map): coluna direita`, commit `302eeeb`) ficou
> **3 dias** só na branch `cursor/fix-map-chrome-canonical-spacing`, nunca chegou à `main` nem
> ao app publicado. Prompt executado + correção feita **não é o mesmo** que correção entregue.

**Definição de "pronto":** um prompt de correção/fix só está concluído quando o commit
aparece em `git log origin/main` — não quando aparece só em `git log` da branch local/feature.

| Etapa | Obrigatório | Comando |
|---|---|---|
| 1. Executor implementa + valida (`arch_check.sh`, analyze, testes) | ✅ | — |
| 2. Commit por arquivo + push da **branch** | ✅ | `git push -u origin <branch>` |
| 3. Supervisor abre PR + revisor DIFF | ✅ | `gh pr create` · Task `soloforte-revisor` |
| 4. Gate (P0/P1 bloqueia; path crítico pede ok; baixo risco + No findings segue) | ✅ | ver supervisor |
| 5. Auto-merge nativo **rebase** | ✅ | `gh pr merge --auto --rebase` — nunca `--admin`, nunca squash |
| 6. Encerramento honesto | ✅ | `gh pr view --json state,mergedAt,mergeStateStatus,autoMergeRequest,url` |

**Entregue** só com `mergedAt` (SHA em `origin/main`).  
**Não entregue:** `auto-merge armado, pendente de CI — ainda não está na main` + URL do PR.  
**Não entregue:** `autoMergeRequest` nulo e não merged (GitHub desarmou).

- ❌ Proibido `git push origin main` e `gh pr merge --admin`
- ❌ Proibido dizer "correção feita" com o código só na branch **ou** só com auto-merge armado
- ✅ Paths críticos (drawing, agenda, `core/database`, `core/ui/sheets`, `ui/screens/map`, `ui/components/map`) pedem ok no chat antes do `--auto --rebase`
- ✅ Cadeado: `docs/03_ENFORCEMENT/supervisor-merge-gate.md`
- ✅ Aplica-se a **todo** prompt neste repositório — ver `.agent/Prompt.md` (REGRA-ENTREGA-1)

-----

## FRONTEIRAS ENTRE MÓDULOS

Comunicação cross-module **APENAS** via `lib/core/contracts/`:

| Contrato | ADR | Implementador típico | Consumidores |
|---|---|---|---|
| `IClientLookup` | 015 | consultoria | drawing, agenda, marketing, carteira, visitas, dashboard |
| `IFarmLookup` | — | consultoria | drawing, ndvi, marketing |
| `IFieldLookup` | 022 | consultoria + drawing via `ChainedFieldLookup` em `main.dart` (ADR-042) | drawing, ndvi |
| `IVisitSessionLookup` | 020 | visitas | agenda, consultoria, dashboard |
| `IVisitClientLookup` | 020 | visitas | map |
| `IReportWriter` | 013 | consultoria/relatorios | visitas |
| `IAgendaSessionBridge` | — | agenda | agenda_ai |
| `IAgendaObservable` | — | agenda | map |
| `IOpportunityLookup` | — | carteira | map |
| `IMarketingCaseReportsLookup` | 050 | marketing | consultoria/relatorios |
| `IUserLocationLookup` | — | settings/dashboard | (sem consumidor ativo no app — contrato legado) |
| `IOccurrenceRead` | — | consultoria | map |
| `IDrawingFieldWriter` | 038 | drawing | consultoria (via adapter) |
| `IProducerInviteWriter` | 039 | produtor | auth/settings |
| `IProducerPropertyGateway` | 040 | consultoria | produtor |
| `IOccurrenceAccessReader` | 041 | produtor | map |
| `IProducerCropCalendar` | 062 | produtor (lê `drawings`, escreve via `IDrawingFieldWriter`) | produtor |
| `IDrawingSyncQuota` | 066 | planos (`cloudTalhaoLimit` + carimbo admin) | drawing (sync push) |
| `ISharedConsultantCadastroWriter` | 079 | consultoria | produtor, ui |
| `IDrawingOwnedCopyWriter` | 079 | drawing | consultoria |
| `IDrawingVisibleFieldResolver` | 078 | drawing | ndvi, ui/map, `core/state` |
| `INdviFieldCacheRetarget` | 078 | ndvi | `core/state/map_ndvi_overlay` |

Estoque (ADR-067) não depende de outro módulo e não expõe contrato. O saldo fica em `lib/modules/estoque/`.

**Dependências proibidas (diretas):**

```
drawing/     ❌ → consultoria/
agenda/      ❌ → consultoria/
consultoria/ ❌ → drawing/ ou agenda/ ou marketing/
visitas/     ❌ → consultoria/ ou drawing/ (só via contratos)
estoque/     ❌ → qualquer modules/
qualquer modules/ ❌ → estoque/
```

Se precisar cruzar fronteira → contrato em `core/contracts/` + ADR novo.

-----

## MÓDULOS DELETADOS — NUNCA REFERENCIAR

| Módulo | Status | Substituto |
|---|---|---|
| `lib/modules/reports/` | DELETADO (ADR-034) | `lib/modules/consultoria/relatorios/` |
| `lib/modules/consultoria/agenda/` | DELETADO (ADR-018) | `lib/modules/agenda/` |
| `lib/modules/relatorios/` (top-level) | NÃO EXISTE | `lib/modules/consultoria/relatorios/` |

-----

## ESTRUTURA DE PASTAS (referência)

```
lib/
├── core/
│   ├── contracts/         ← contratos inter-módulos
│   ├── database/          ← database_helper.dart (schema v63)
│   ├── domain/            ← FieldMapEntity (canônico — Etapa 3)
│   ├── router/            ← app_router.dart (única exceção core→modules)
│   └── state/
├── modules/
│   ├── agenda/            ← planejamento agronômico
│   ├── consultoria/       ← clientes, fazendas, talhões, ocorrências
│   │   └── relatorios/    ← ADR-013 (relatorios_v2)
│   ├── drawing/           ← geometrias, KML/KMZ
│   ├── map/               ← domínio/adapters leves (NÃO é o host UI do mapa)
│   ├── visitas/           ← sessões de visita (ADR-023)
│   ├── produtor/          ← propriedade do produtor (ADR-039/040)
│   ├── estoque/           ← insumos do produtor (ADR-067)
│   └── settings/
└── ui/                    ← host Map-First (chrome, layers, overlays)
    ├── components/
    │   ├── app_shell.dart      ← SmartButton FAB ÚNICO
    │   ├── smart_button.dart   ← NUNCA ALTERAR
    │   └── map/                ← MapBottomSheet, controls, layers sheet
    └── screens/
        ├── private_map_screen.dart ← tela principal Map-First
        └── map/                    ← controllers, handlers, orchestrator
```

**Regras por módulo:** ler `lib/modules/<modulo>/AGENTS.md` ou `lib/core/AGENTS.md` / `lib/ui/AGENTS.md`.

### Fronteira Map-First (política 4A — oficial Ago/2026)

| Camada | Onde vive | Exemplos |
|---|---|---|
| **Host UI do mapa** | `lib/ui/screens/map/` · `lib/ui/components/map/` · `private_map_screen.dart` | chrome coluna direita, layers, sheets do mapa, orchestrator |
| **Módulo `map/`** | `lib/modules/map/` | adapters (`FieldMapAdapter`), providers/observers finos, widgets de visita ainda colocados |
| **Entidade visual compartilhada** | `lib/core/domain/field_map_entity.dart` | `FieldMapEntity` — não duplicar em `modules/map/domain/` |

- Correções de **chrome / sheets / overlay** → editar **`lib/ui/`** (não procurar só em `modules/map/`).
- **Proibido** migrar em massa `ui/ → modules/map/` sem ADR + aprovação explícita (isso seria política **4B**, fora de escopo).
- Ninguém importa `modules/map` de outro módulo de domínio; UI pode compor o mapa.

-----

## REGRAS DE EXECUÇÃO

### O agente DEVE

- Fazer PASSO 0 (find/rg) antes de qualquer ação
- Sugerir abordagem antes de executar em mudanças estruturais
- Declarar bounded context antes de qualquer mudança
- Respeitar `kFabSafeArea = 76dp` em layouts com scroll
- Rodar `arch_check.sh` ao final e confirmar Exit 0

### Tom de voz — texto na tela

- Fonte: `docs/UX_TOM_DE_VOZ.md`. Ler antes de criar ou alterar texto que aparece no app (título, botão, estado vazio, erro, confirmação)
- Falar como colega de campo: "você", frases curtas, sem jargão, sem culpar quem usa
- Estado vazio e erro dizem o próximo passo
- Nunca exibir exceção crua (`$e`): usar `userFacingError`

### Padrão de bottom sheets

- Wrapper padrão: `lib/core/ui/sheets/soloforte_sheet.dart`
- Tokens visuais: `lib/core/ui/sheets/sheet_tokens.dart`
- Não duplicar handles, títulos ou botões de fechar fora do padrão
- **REGRA-SHEET-BLAST-1:** mudança em `core/ui/sheets/` é transversal (8+ bounded contexts). Antes de alterar: `rg showSoloForteSheet` + `rg 'backgroundColor: Colors.transparent'`. Ver `.agent/AUDITORIA_REGRESSAO_IPA210.md`
- **REGRA-SHEET-VISUALS-1 / REGRA-SHEET-CONTRAST-1:** conteúdo de sheet resolve cor só por `SoloForteSheetVisuals.of(context)`. Proibido fora de `lib/core/ui/sheets/`: token cru (`SoloForteSheetSkinIos.` / `SoloForteSheetSkinLight.` / `SoloForteSheetTokens.`) e `isIos ? … : Colors.white|black`. Legado só em `tool/sheet_*_legacy_allowlist.txt` (só encolhe). Ver `design/sheets.md` → “Contrato de consumo”.
- **REGRA-ICON-1:** sheets, cards e botões não ganham `Icons.*` / `CupertinoIcons.*` / `SFIcons.*` decorativo. Contagem legada por arquivo em `tool/icon_legacy_allowlist.txt` (só diminui). Ícone que é a própria ação leva `// icone-acao: motivo`. Guarda: `tool/icon_ratchet_check.sh`, chamada pelo `arch_check.sh`.
- **REGRA-MAP-CHROME-1:** coluna direita do mapa travada em `kMapActionColumnBottomInset` — nunca `mapSheetChromeInsetProvider`. Ver `.agent/Prompt.md`. Host UI: `lib/ui/` (política 4A).

### O agente NÃO DEVE

- Refatorar fora do escopo definido
- Mover arquivos sem instrução explícita
- Alterar estado global sem revisão
- Criar rotas novas sem aprovação explícita
- Improvisar contratos de dados

-----

## CHECKLIST DE VALIDAÇÃO FINAL

```
[ ] arch_check.sh → Exit 0?            SIM
[ ] flutter analyze sem erros novos?    SIM
[ ] Testes passando?                    SIM
[ ] Módulos fora do escopo alterados?   NÃO
[ ] Navegação mudou?                    NÃO
[ ] Tema mudou?                         NÃO
[ ] Contrato de dados alterado?         NÃO (ou ADR criado)
[ ] Apenas o módulo alvo foi afetado?   SIM
[ ] SHA em origin/main (mergedAt)?      SIM — auto-merge armado NÃO conta (REGRA-ENTREGA-1)
```

-----

## FORMATO DE ENTREGA

- Mudanças no app → commits por módulo, PR rebaseado na `main` (REGRA-ENTREGA-1). Auto-merge armado não é entrega.
- Prompts para agente → arquivo `.md` em `prompt/`
- Documentação humana → `.md` na raiz ou `docs/`
- Prompts para agente → arquivo `.md` em `prompt/`
- Documentação humana → `.md` na raiz ou `docs/`

-----

## ADRs ATIVOS (008–085)

| ADR | Decisão |
|---|---|
| 008 | Riverpod normalization |
| 009 | relatorios/ e publicacoes/ em consultoria/ |
| 010 | FarmName proxy |
| 011 | Marketing cases |
| 012 | Módulo planos |
| 013 | relatorios/ domain (relatorios_v2) |
| 014 | Occurrence schema v14 |
| 015 | IClientLookup contract |
| 016 | Query params navegação cliente |
| 017 | clientId relatorio domain |
| 018 | consultoria/agenda/ deletado |
| 019 | Drawing client notifier |
| 020 | Visitas-consultoria contract |
| 022 | NDVI module + IFieldLookup |
| 023 | Módulo visitas |
| 024 | Visitas blindagem completa |
| 025 | Módulo map |
| 027 | Padrão visual unificado |
| 032 | Settings user profile |
| 033 | Visitas bounded context |
| 034 | reports/ deletado (ver `docs/01_BASELINE/`) |
| 035 | DT isolated marker layers |
| 036 | Bypass temporário v1.1 |
| 037 | Drawing remote store |
| 038 | IDrawingFieldWriter contract |
| 039 | IProducerInviteWriter contract |
| 040 | IProducerPropertyGateway |
| 041 | IOccurrenceAccessReader |
| 042 | NDVI ChainedFieldLookup + cache + fetch lazy |
| 044 | Whitelist oficial de StateNotifier/ChangeNotifier legados |
| 045 | Contratos NDVI e visita ativa |
| 046 | Contratos Agenda AI |
| 047 | OccurrenceSummary campos ricos (IReportWriter) |
| 048 | Agenda session mirror visit sessions |
| 049 | IDrawingFieldWriter.linkFieldToFarm |
| 050 | IMarketingCaseReportsLookup (consultoria ↔ marketing) |
| 051 | Carteira remote sync (espelho SQLite + SyncModule tier 1) |
| 052 | Relatório combinado persistido (SQLite v46 + sync tier 1) |
| 055 | Histórico factual do talhão no HTML da ocorrência (SQLite v49, `field_id` local) |
| 056 | Ordem de aplicação em três campos (SQLite v49, espelho em `recomendacoes`) |
| 057 | Rota sugerida da visita (paradas locais, sem sync) |
| 058 | Término do plantio e ciclo na ocorrência (SQLite v51 + sync tier dos campos de plantio) |
| 059 | Dados do plantio por safra nas ocorrências do talhão (SQLite v52, Plantio mais recente substitui o talhão) |
| 060 | Visita de campo no mapa entra na agenda (mesmo UUID) e gera relatório ao encerrar |
| 061 | Calendário do produtor só após confirmação da visita pelo consultor |
| 062 | Calendário do produtor: estádios da soja e plantio do talhão |
| 063 | Plantio em duas fases (execução + validação / só emergência) |
| 064 | Campo de teste é a área do case Resultado/Avaliação (`marketing_cases.drawing_id`) |
| 065 | Resultado: múltiplas fotos (1–5) com capa legada + carrossel |
| 066 | Cota de talhões sincronizados (Desenho) + isenções case/produtor + enforcement servidor |
| 067 | Estoque do produtor: item, entrada, saída e saldo (SQLite v59 + sync tier 1) |
| 068 | Confirmação do manejo da soja: feita ou não feita, sem concluir só pela data (SQLite v60, `soy_manejo_confirmations`) |
| 069 | Leitura do cadastro vinculado só com campos de contato (`get_linked_client`) |
| 070 | Fotos e áudio da ocorrência para o produtor vinculado (Storage, sem SQLite) |
| 071 | Cliente compartilhado entre consultores; retrato em `producer_client_links.identity_json` (SQLite v61) |
| 072 | Política de versão da loja: aviso leve e bloqueio obrigatório (Supabase, sem SQLite) |
| 073 | Ocorrências e cases no calendário da agenda (somente leitura, sem schema) |
| 074 | Plantio informado pelo produtor no talhão do consultor (SQLite v62, `producer_field_plantings`) |
| 075 | Story do Resultado: cinco linhas opcionais na publicação (`story_linhas_json`, sem SQLite) |
| 076 | Fazenda digitada no case de marketing (`fazenda_nome`, sem SQLite) |
| 078 | NDVI e id visível do talhão após dedupe de geometria (sem SQLite novo) |
| 077 | Painel lê os talhões desenhados e liga a ocorrência pelo pino só em memória (sem schema) |
| 079 | Cadastro compartilhado vira cadastro do consultor que recebe (SQLite v63) |
| 081 | Avaliação: fotos sem limite por comparação (`fotos_extras` em `avaliacoes_json`) |
| 082 | NDVI: `spectral_index` em `ndvi_cache` (SQLite v65); downgrade v65→v64 mantém só NDVI |
| 085 | Localização GNSS (`LocationService`, `UserLocationFix`, settings, providers) em `core/location/` |

Detalhes: `docs/02_ARQUITETURA_ATIVA/ADR-*.md`

-----

## HIERARQUIA DE AUTORIDADE (conflito entre docs)

1. `docs/01_BASELINE/ARCH_BASELINE_v1.1_SCORE_90.md`
2. `docs/01_BASELINE/FILOSOFIA_MARCA.md` (identidade de produto / copy / UX)
3. `docs/02_ARQUITETURA_ATIVA/bounded_contexts.md`
3. ADRs em `docs/02_ARQUITETURA_ATIVA/`
4. Este `AGENTS.md`
5. `lib/**/AGENTS.md` do módulo afetado
6. `docs/03_ENFORCEMENT/enforcement-rules.md` + `docs/03_ENFORCEMENT/supervisor-merge-gate.md`

### O que ler (índice operacional)

| Precisa de… | Ler |
|---|---|
| Verdade do produto / proibições | Este `AGENTS.md` |
| Filosofia de marca (SIMPLES. PODEROSO. SEU.) | `docs/01_BASELINE/FILOSOFIA_MARCA.md` |
| Memória operacional (sync, IPA, preferências) | `.agent/AGENT_MEMORIA.md` (**canônico**) |
| Regras de execução do agente | `.agent/AGENT_REGRAS.md` (**canônico**) |
| Sheets / chrome mapa (anti-regressão) | `.agent/AUDITORIA_REGRESSAO_IPA210.md` · `.agent/Prompt.md` · `design/sheets.md` |
| Fronteira Map-First (`ui/` vs `modules/map`) | Este `AGENTS.md` → “Fronteira Map-First (política 4A)” · `lib/ui/AGENTS.md` · `lib/modules/map/AGENTS.md` |
| Cadeado de merge / papéis dos agentes | `docs/03_ENFORCEMENT/supervisor-merge-gate.md` · `.cursor/rules/soloforte-supervisor.mdc` |
| Workflow Cursor (executor) | `.cursor/skills/soloforte-task/SKILL.md` |
| IPA / archive | `AGENTIPA.md` |

**Não usar como verdade ativa:** `PROJECT_RULES.md`, cópias em `prompt/AGENT_*.md` (stubs), auditorias em `docs/05_HISTORICO/`, snapshots antigos com schema v40.

**Canônico de memória/regras:** `.agent/AGENT_*` vence. `prompt/AGENT_*` só redireciona.

-----

## PRINCÍPIOS NÃO NEGOCIÁVEIS

> Zero achismo. Zero dado inventado. Zero refatoração oportunista.
> Arquitetura > rapidez. Contrato > UI. Estado previsível > mágica.

Produto: **SIMPLES. PODEROSO. SEU.** — transformar complexidade em decisões simples e produtivas.  
Detalhe: `docs/01_BASELINE/FILOSOFIA_MARCA.md`.
