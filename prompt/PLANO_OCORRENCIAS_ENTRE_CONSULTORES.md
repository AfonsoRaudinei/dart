# Plano — ocorrências não chegam ao consultor que recebe

Planejado em 05/12/2026 (Opus). Execução: Sonnet. **Status: opção A escolhida e implementada na branch. SQL ainda não aplicado em produção.**

Mudanças em relação ao plano abaixo:
- Sem espelho da regra no app (`destinatarioPodeVerOcorrencias`): o servidor decide sozinho.
- Busca por talhão continua só como alternativa: o servidor não tem `field_id`, unir não traria nada.
- Migration `20261205230000` (depois de `producer_field_plantings`, já aplicada por outra branch).
- PR 3 não foi feito.

Módulos: `produtor/` · `core/access` · `lib/ui/components/shared_clients` · Supabase.
Ler antes: `AGENTS.md`, `lib/modules/produtor/AGENTS.md`, `lib/ui/AGENTS.md`, ADR-069/070/071.

## Causa (conferida em produção, só leitura)

- A policy `occurrences_select_authorized` e o RPC `list_occurrence_share_client_ids_for_producer`
  (`supabase/migrations/20261203213000_...sql`) exigem Bronze+ de quem envia **e** de quem recebe.
- Nos 5 vínculos consultor→consultor (4 ativos) quem envia passa e quem recebe não.
  O cliente tem 24 ocorrências; quem recebe lê zero.
- O app repete o bloqueio: `producer_link_repository.dart:188-200` (e engole o erro).
- Tentativas anteriores (`cc518b58`, `b6c4dff2`, `f1004a28`, `17e1687d`, `147bd8f5`) mantiveram
  a regra dos dois lados: mudaram mensagem, backfill ou envio.

Secundário:
- `field_id` não sobe: 100 de 100 ocorrências vivas no servidor estão sem ele. O casamento por
  talhão e o backfill nunca acham nada.
- Quem envia tem 18 ocorrências sem `client_id`. Não dá para saber pelo servidor se são desse cliente.
- `_loadOccurrences` (`:551-600`): `limit(50)`, busca por talhão só se a por cliente vier vazia, erros engolidos.

## Decisão do dono

**A (recomendada):** manter o vínculo (ADR-071). Quem recebe ganha cópia no aparelho, só leitura,
atualizada enquanto o vínculo durar. O original não muda e nada duplica em quem envia.
Consultor que recebe deixa de precisar de plano; o plano de quem envia continua exigido.
Produtor não muda.

**B:** cópia própria e editável no servidor (ids e `user_id` novos). Exige ADR nova (a partir da 074),
isenção de cota (ADR-066), remapear relatórios, copiar mídia por Edge Function, dedupe de pins
e regra de reenvio. Risco alto. Se for a escolha, replanejar: os passos abaixo não servem.

Em A, quem recebe **perde a cópia se o vínculo for revogado**.

## Passos (A)

### PR 1 — SQL
Arquivo novo `supabase/migrations/20261205120000_consultant_recipient_occurrence_read.sql`:
1. **Travar `perfis.role` (bloqueante).** Conferido: `authenticated` pode alterar o próprio `role`
   e não há trigger. Sem trava, um produtor vira "consultor" e escapa do plano. Antes, `rg` no app
   por escrita em `perfis.role` (cadastro/troca de perfil) para o trigger não quebrar esse fluxo.
2. Função `vinculo_destinatario_pode_ver_ocorrencias(p_user)` (`security definer`, `search_path`):
   true se consultor; senão `consultor_pode_compartilhar_ocorrencias(p_user)`. Sem acesso `anon`.
3. Recriar o RPC e a policy iguais aos da `20261203213000`, trocando só a checagem de `auth.uid()`.
4. `notify pgrst`. Sem update de dados.
5. Teste `test/supabase/consultant_recipient_occurrence_read_migration_test.dart` (falha hoje).

### PR 2 — App
1. `producer_link_occurrence_policy.dart`: `destinatarioPodeVerOcorrencias(...)`, espelho do SQL.
2. `producer_link_repository.dart`: remover o bloqueio local por plano (o servidor decide);
   registrar erro no log. Revisar `loadAuthorizedOccurrenceFieldIds` e `loadLinkedClientNames`.
3. `_loadOccurrences`: unir cliente + talhão por `id`, ordenar, limite 500, logar erro.
   Arquivo já tem 900 linhas: pôr o merge em `producer_link_models.dart`.
4. `shared_client_detail_sheet.dart`: texto "Quem compartilhou precisa do plano Bronze ou maior
   para enviar ocorrências." Conferir antes `docs/UX_TOM_DE_VOZ.md`.
5. Docs: adendo em ADR-071 (Limites), `docs/case.md` (regra de ocorrência no vínculo), `.agent/AGENT_MEMORIA.md`.
6. Testes: política (consultor free = true, produtor free = false, produtor Bronze = true) e merge sem repetição.

### PR 3 — opcional
Preencher `client_id` pelo talhão local antes do push (via `IFieldLookup`, sem importar `drawing/`),
para as ocorrências sem cliente.

## Validação

- `flutter test test/modules/produtor test/supabase test/modules/consultoria test/ui/components/map`
- `flutter analyze lib/` e `./tool/arch_check.sh` (Exit 0)
- No banco, `begin; set local role authenticated; set local request.jwt.claims=...; ...; rollback;`:

| Quem | Esperado |
|---|---|
| 4 consultores que recebem | 24 (hoje 0) |
| vínculo revogado / sem vínculo | 0 |
| produtor sem plano | 0 |
| produtor Bronze | igual a antes |
| quem envia | as próprias |
| consultor tentando mudar `role` | recusado |

- No app, com duas contas: Sincronizar → ficha Compartilhado lista, mapa mostra pins sem edição,
  fotos abrem; em quem envia nada duplica; ao revogar, as cópias somem.
  Foto que nunca subiu do aparelho de quem envia só chega depois de ele sincronizar (ADR-070).

## Entrega

PR 1 → aprovação do dono para aplicar em produção (`pyoejhhkjlrjijiviryq`) → aplicar e validar →
PR 2 → novo IPA. REGRA-ENTREGA-1: só está entregue com SHA em `origin/main`; no aparelho, só com o IPA instalado.

## Não verificado

- App e testes não foram executados.
- Se as 18 ocorrências sem cliente são do cliente compartilhado.
- Se relatórios compartilhados têm bloqueio parecido.
