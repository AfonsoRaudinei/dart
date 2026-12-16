# ADR-076 — Fazenda digitada no case de marketing

**Data:** 16/12/2026  
**Status:** APROVADO  
**Módulos:** `marketing/`, Supabase `marketing_cases`, timbre HTML

## Contexto

O case guarda produtor e fazenda num texto só (`produtor_fazenda`) e o
relatório usa esse texto como título. A cidade fica na linha de contexto e o
talhão some no antes/depois. O relatório de ocorrência já identifica cliente,
fazenda e talhão no subtítulo.

## Decisão

1. **Dado remoto** — nova coluna `marketing_cases.fazenda_nome TEXT`
   nullable. Sem índice, sem backfill.
2. **Null** — chave ausente, string vazia ou só espaço = sem fazenda.
   Case antigo continua com `produtor_fazenda` no primeiro trecho da linha.
3. **Entidade** — `MarketingCase.fazendaNome`. `toJson` sempre inclui
   `fazenda_nome` (string ou null). `toRemoteRow` preserva null para o
   upsert apagar uma fazenda antiga.
4. **Repositório** — `fazenda_nome` entra em `remoteColumns`. O cache local
   (`marketing_cases.db`, blob JSON) não precisa de migration. O SQLite
   principal (schema v62) não muda.
5. **Ficha** — campos separados Produtor e Fazenda. Local continua o nome
   do talhão. Cidade continua a localização. O texto digitado é a fonte.
   O seletor de cliente só preenche o produtor quando o campo está vazio.
6. **Relatório** — subtítulo `Produtor · Fazenda · Talhão · Cidade · data`.
   O título é o produto. O consultor fica só na assinatura.

## Não-objetivos

- Puxar produtor ou fazenda do polígono desenhado.
- Alterar a story HTML ou a ficha de leitura do pin.
- Reescrever cases já salvos.
