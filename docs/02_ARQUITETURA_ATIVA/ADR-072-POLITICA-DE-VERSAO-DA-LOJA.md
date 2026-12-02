# ADR-072 — Política de versão da loja

**Status:** migration no repositório (`20261201223000_app_release_policy.sql`), ainda não aplicada no projeto remoto.  
**Data:** 01/12/2026  
**Bounded context:** `core`

## Problema

A loja atualiza o aplicativo sozinha. O SoloForte não avisa que existe versão nova e não corta uma versão que deixou de ser compatível.

## Decisão

1. Duas versões por plataforma (`ios` e `android`): `min_version` bloqueia e `latest_version` só avisa.
2. A comparação usa `major.minor.patch`. O que vier depois de `+` é ignorado.
3. Falha aberta: sem rede, versão ilegível ou plataforma que não é loja, o app segue. O bloqueio offline só permanece quando o cache já diz que esta versão instalada está abaixo de `min_version`.
4. O aviso leve não volta a partir de cache velho. Quem dispensa grava a `latest_version`. O aviso só retorna quando essa versão muda. Tocar em Atualizar também dispensa, para o sheet não reabrir enquanto a loja abre.
5. Isto não usa a versão mínima das feature flags. O bloqueio vale antes do login.

## Como

- Tabela `public.app_release_policy`, uma linha por plataforma. RLS com `SELECT` para `anon` e `authenticated`. Sem escrita para esses papéis: o app só lê.
- O gate fica no `builder` de `MaterialApp.router`, por cima de qualquer rota, inclusive o login. Não há rota nova e o SQLite não muda.
- Abaixo de `min_version`: tela cheia com um botão para a loja, sem dispensa.
- Abaixo só de `latest_version`: sheet dispensável. Arrastar ou tocar fora também dispensa.
- No dia em que a migration entrar, `min_version` e `latest_version` nascem iguais à versão do `pubspec` (`1.39.0`), nas duas lojas. Ninguém é avisado nem bloqueado por isso.

## Limites

- Quem não consegue ler a política continua no app, salvo o bloqueio já gravado no aparelho.
- A migration ainda não está no projeto remoto. Até ela ser aplicada, a leitura falha e o app permanece aberto.
