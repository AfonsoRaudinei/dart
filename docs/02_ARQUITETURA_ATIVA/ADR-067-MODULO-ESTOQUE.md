# ADR-067 — Módulo Estoque

**Status:** ATIVO  
**Data:** Nov/2026  
**Relacionados:** ADR-008 · ADR-051

## Contexto

O produtor precisa registrar insumos com entrada, saída e saldo. Não existe
entidade de estoque. Produto do case, categoria da carteira e dose da
ocorrência são outros contextos e não carregam saldo.

## Decisão

1. `lib/modules/estoque/` é um bounded context fechado. Não importa outro
   `modules/` e nenhum `modules/` o importa.
2. Não há interface em `core/contracts/`. Nenhum outro módulo lê ou grava o
   saldo. Cruzar essa fronteira exige contrato neutro e ADR novo.
3. O saldo não é coluna. É a soma das entradas menos a soma das saídas dos
   movimentos com `deleted_at` nulo. Saída acima do saldo é rejeitada no
   domínio.
4. Persistência em SQLite v59 (`estoque_itens`, `estoque_movimentos`), com
   `user_id`, `sync_status` e soft delete. Espelho Supabase com RLS
   `user_id = auth.uid()`. `EstoqueSyncModule` é tier 1. Sem JWT, o sync é
   no-op.
5. Rota L1 `/estoque`, irmã de `/map`. Menu e acesso só do papel `produtor`.
   Formulários em `showSoloForteSheet`. Sem sub-rota e sem chrome do mapa.
6. O item não tem fazenda, cidade nem cliente.

## Não-objetivos

- Reusar lançamento da Carteira ou `produto_utilizado`.
- Exibir estoque no calendário, no mapa ou na ocorrência.
- Liberar a rota para o papel `consultor`.
