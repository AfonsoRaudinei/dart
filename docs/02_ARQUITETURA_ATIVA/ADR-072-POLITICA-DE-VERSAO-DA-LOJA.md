# ADR-072 — Política de versão da loja

**Status:** migration aplicada no projeto remoto `pyoejhhkjlrjijiviryq` em 03/12/2026 (`20261201223000_app_release_policy.sql`).  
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
- No dia em que a migration entrou, `min_version` e `latest_version` nascem iguais à versão do `pubspec` (`1.39.0`), nas duas lojas. Ninguém é avisado nem bloqueado por isso.

## Operação

O operador altera as versões no **SQL Editor** do Supabase (ou via CLI). O app **só lê** — não há API de escrita para `anon`/`authenticated`.

**Em vigor** (08/12/2026, migration `20261208100000_app_release_policy_141.sql`, `ios` e `android`; `store_url` não muda):

| Papel | Coluna | Valor |
|---|---|---|
| Bloqueio | `min_version` | `1.40.0` |
| Aviso leve | `latest_version` | `1.41.0` |

Quem está abaixo de `1.40.0` não continua. Quem está em `1.40.0` (abaixo de `1.41.0`) vê o aviso leve. Quem já está em `1.41.0` não vê aviso. A comparação ignora o que vem depois de `+`.

O botão Atualizar só acha `1.41.0` na loja depois que a Apple aceitar o IPA 386. Até lá a loja aprovada segue `1.40.0` (IPA 377). O candidato `1.41.0+386` ainda não está na loja; o número de build não entra na comparação.

```sql
update public.app_release_policy
set min_version = '1.40.0',
    latest_version = '1.41.0',
    updated_at = now()
where platform in ('ios', 'android');
```

**Aviso leve** — subir só `latest_version` (quem está abaixo vê o sheet dispensável):

```sql
update public.app_release_policy
set latest_version = '1.40.0',
    updated_at = now()
where platform = 'ios';

update public.app_release_policy
set latest_version = '1.40.0',
    updated_at = now()
where platform = 'android';
```

**Bloqueio obrigatório** — subir `min_version` acima da versão que deve parar. O gate bloqueia quando a instalada é **estritamente menor** que `min_version` (comparação `major.minor.patch`).

Exemplo: cortar quem ainda está em `1.39.x` — usar `min_version` `1.40.0` (e alinhar `latest_version`):

```sql
update public.app_release_policy
set min_version = '1.40.0',
    latest_version = '1.40.0',
    updated_at = now()
where platform = 'ios';

update public.app_release_policy
set min_version = '1.40.0',
    latest_version = '1.40.0',
    updated_at = now()
where platform = 'android';
```

Deploy da migration no remoto (referência): `supabase db query --remote --yes -f supabase/migrations/20261201223000_app_release_policy.sql` e, se necessário, `supabase migration repair 20261201223000 --status applied --linked --yes`.

## Limites

- Quem não consegue ler a política continua no app, salvo o bloqueio já gravado no aparelho.