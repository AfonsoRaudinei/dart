# ADR-074 — Plantio informado pelo produtor no talhão do consultor

**Status:** ATIVO
**Data:** Dez/2026
**Relacionados:** ADR-062 · ADR-066 · ADR-038

## Contexto

O talhão do vínculo era somente leitura (ADR-062): a cópia local é
substituída e não sobe para a nuvem. O produtor não tinha onde informar
cultivar, data de plantio e ciclo.

## Decisão

1. Tabela `producer_field_plantings` (SQLite v62 e Supabase), chave
   `(user_id, field_id)`, com RLS só para o próprio produtor.
2. `field_id` é o id do desenho do consultor, sem o prefixo `vinc_`.
3. O desenho não é alterado. Na leitura, o valor do desenho vale; o registro
   do produtor completa o que está vazio.
4. O produtor edita só os campos vazios no desenho.
5. Limpar grava null. Não há delete.
6. Sync tier 1: baixa, depois envia; vence o `updated_at` mais recente.
7. Talhão próprio continua gravando em `drawings`, agora também `material`.
8. Ciclo aceito: 30 a 365 dias.

## Limites

- O consultor não vê o que o produtor informou.
- A cópia `vinc_` não traz cultivar, plantio nem ciclo do consultor. A
  precedência só atua quando o desenho no aparelho tem esses dados.
