# Plano — limite de talhões sincronizados (Desenho)

**Status:** **Concluído** (fases 0–6 na `main` · deploy Supabase **28/11/2026**)  
**ADR:** `docs/02_ARQUITETURA_ATIVA/ADR-066-DRAWING-SYNC-QUOTA.md` · `docs/case.md`

**Decisões do produto (Nov/2026):**

| Decisão | Escolha |
|---|---|
| Desenhos de case de marketing ou vinculados ao produtor | **(a) isentos do teto** |
| Mensagem ao usuário quando o teto bloqueia (fase 5) | **Sim** |
| Plano desconhecido / cache indisponível | Fail-closed: mantém `pending_sync`, não perde local |
| Quem já passou do teto | Não rebaixar nuvem; só bloquear **novos** envios |
| Contagem | `deleted_at is null` + `properties.ativo` (confirmar tipos não-talhão em auditoria) |

**Fontes:** `AGENTS.md`, `docs/case.md`, `planos/AGENTS.md`, `drawing/AGENTS.md`, precedente `INdviRefinedEntitlement`.

---

## Entregas na `main` (referência)

| Fase | PR / artefato |
|---|---|
| 1 ADR | ADR-066 + `AGENTS.md` |
| 2 Contrato | `IDrawingSyncQuota` (#701…) |
| 3 Cliente | `DrawingSyncService` cota (#703) |
| 4 Servidor | `supabase/migrations/20261128130000_drawing_sync_quota.sql` (#704) |
| 5 UX | SnackBar + CTA Meu Plano (#705) |
| 6 Docs | `docs/case.md` (#708) |

---

## Deploy produção (SoloForte Dart · `pyoejhhkjlrjijiviryq`)

**28/11/2026** — com ok explícito; via **Supabase CLI** (`supabase db query --remote --yes -f …`). MCP Cursor (`Unrecognized client_id`) não usado.

Migrations aplicadas e marcadas com `migration repair --status applied`:

| Versão | Arquivo |
|---|---|
| `20261117` | `occurrences_plantio_validacao.sql` |
| `20261121120000` | `marketing_cases_drawing_id.sql` (pré-requisito da cota) |
| `20261121140000` | `teste_execucoes.sql` |
| `20261121153000` | `marketing_cases_teste_execucao_id.sql` |
| `20261126120000` | `client_perfil_atendimento.sql` |
| `20261128130000` | `drawing_sync_quota.sql` |

**Drift:** `20261126084043` (patch dashboard, mesmo SQL que `20261126120000`) → `migration repair --status reverted`.  
**Checagem:** `supabase migration list --remote` sem drift · `supabase db push --remote --dry-run` → up to date.

---

## Fase 0 — CI / bombas de data ✅

**Entregue na `main`:**

- `test(marketing): reference fixa na janela pública` — `reference:` em `isVisibleOnMapForProducer`
- `test(ndvi): chips relativos` — `ndviDateChipLabel` + datas ancoradas em `DateTime.now()` civil
- `tool/arch_check.sh` — `REGRA-TEST-CLOCK` (warning-only)

---

## Fases 1–6 ✅

Todas entregues; ver ADR-066 e tabela de PRs acima. Servidor **depois** do cliente (apps em campo não recebem erro opaco).

---

## Ordem de execução (histórico)

`1 (ADR) → 2 (contrato) → 3 (cliente) → 4 (servidor) → 5 (UX) → 6 (docs final)`