# ADR-075 — Story do Resultado: cinco linhas opcionais na publicação

**Data:** 07/12/2026  
**Status:** APROVADO  
**Módulos:** `marketing/`, Supabase `marketing_cases`

## Contexto

A story da foto do case Resultado sempre imprime produto, ganho por hectare,
de quanto para quanto, retorno e a faixa da marca (cidade e safra). O
consultor precisa escolher o que entra na imagem. Os números continuam
obrigatórios no cadastro e no relatório HTML. Case antigo, sem a coluna,
mantém o rodapé de hoje.

## Decisão

1. **Dado remoto** — nova coluna `marketing_cases.story_linhas_json TEXT`
   nullable. Sem índice, sem backfill.
2. **Null** — coluna nula, string vazia, JSON inválido ou chave ausente =
   linha ligada. Só `false` explícito desliga. Case antigo sem a coluna
   mostra as cinco linhas.
3. **JSON** — só as chaves desligadas, por exemplo
   `{"ganho":false,"retorno":false}`. Chaves: `produto`, `ganho`, `de_para`,
   `retorno`, `marca`. Todas ligadas gravam `null` (não um objeto vazio),
   para o upsert apagar um JSON antigo.
4. **Entidade** — `StoryLinhasPublicacao` (cinco bool, default todos `true`)
   em `MarketingCase.storyLinhas` (default `StoryLinhasPublicacao.todas`).
   `fromJson` faz o parse. `toJson` sempre inclui `story_linhas_json`
   (string ou null). `copyWith` repassa o objeto; null no `copyWith` não
   apaga.
5. **Repositório** — `story_linhas_json` entra em `remoteColumns`.
   `toRemoteRow` preserva null nessa chave (como `client_id` e
   `deletado_em`). O cache local (`marketing_cases.db`, blob JSON) não
   precisa de migration. O SQLite principal (schema v62) não muda.
6. **Tipo** — `sanitizeCaseParaTipo` zera `story_linhas_json` em
   Antes/Depois e Avaliação. Em Resultado, mantém.
7. **UI** — cinco interruptores só no sheet Resultado, depois do ROI e
   antes das fotos. Criação e edição gravam o valor. Produtividade, custo,
   valor do grão e foto continuam obrigatórios.
8. **Story** — `injectStoryData` faz E da escolha com as flags atuais só
   quando `tipo == resultado`. Outros tipos ignoram o campo (tratam como
   todas ligadas), para um JSON velho não esconder Antes/Depois ou
   Avaliação. Com as cinco desligadas, a `<main class="story split">` ganha
   `so-foto` e o rodapé some; a moldura da foto permanece. Falta de dado
   não aplica `so-foto`.
9. **Fora da story** — relatório HTML e pin do mapa não leem o campo.

## Compatibilidade

- Cases antigos: `story_linhas_json` nulo; as cinco linhas aparecem.
- Apps antigos ignoram a coluna e continuam montando a story completa.
- Religar todas as linhas envia `null` e apaga o JSON no upsert.

## Migration

`supabase/migrations/20261207220000_marketing_cases_story_linhas_json.sql`
(`ADD COLUMN IF NOT EXISTS` + `COMMENT`, idempotente).

**Pré-requisito de release:** aplicar a migration no Supabase **antes** de
publicar a versão do app que grava a coluna. Ela entra em `remoteColumns` e
o upsert falha com `PGRST204` se ela não existir.

## Não-objetivos

- Interruptores em Antes/Depois e Avaliação.
- Esconder números no relatório HTML.
- Mudança de schema do SQLite principal.
