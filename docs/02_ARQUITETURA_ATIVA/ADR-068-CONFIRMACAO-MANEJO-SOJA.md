# ADR-068 — Confirmação das ações do manejo da soja

**Status:** código pronto e migration `20261130130850` aplicada em 30/11/2026 (projeto `pyoejhhkjlrjijiviryq`). App com a tela ainda não distribuído.  
**Data:** 30/11/2026  
**Bounded context:** `core/` (regra e tela) · `produtor/` (dados) · `consultoria/` (entrada na tela) · Supabase  
**Relacionados:** ADR-062 · ADR-066 · ADR-069

## Problema

O cronograma do ADR-066 pintava como "Concluída" qualquer ação com data
passada. O app não sabia se ela tinha sido feita.

## Decisão

1. Quatro situações: **Programada** (data futura), **Aguardando confirmação**
   (data de hoje ou passada, sem resposta), **Feita** (com data real) e
   **Não feita** (motivo opcional). Data passada não conclui nada.
2. **Produtor e consultor** respondem. O produtor confirma também em talhão do
   consultor; plantio, ciclo e desenho continuam somente leitura.
3. A resposta é gravada no **id original** do talhão. A cópia `vinc_<id>` e
   suas partes `__parte_N` apontam para o mesmo id.
4. `cycle_key` separa as safras: a safra do talhão ou, sem ela, a data de
   plantio.
5. **Só acrescenta.** Corrigir cria outra resposta; vale a de `answered_at`
   mais recente e as anteriores aparecem no histórico. Sem update nem delete.
6. Acesso no servidor: dono do talhão ou produtor com vínculo ativo e
   `share_fields`. Autor, nome e papel vêm do servidor.
7. Offline: grava no SQLite (v60) e envia no sync geral (tier 1) ou ao abrir o
   cronograma.
8. O contrato `ISoyManejoConfirmations` fica em `core/contracts/`; produtor e
   consultoria não se importam.

## Limites desta etapa

- A tela do consultor calcula as datas com os parâmetros padrão: os
  parâmetros por fazenda (ADR-066) são de quem os salvou. A resposta é por
  ação, então vale para os dois mesmo com datas diferentes.
- Os dois lados precisam ter a mesma safra (ou data de plantio) no talhão para
  enxergar a mesma resposta.
- `answered_at` usa o relógio do aparelho.
- Não recalcula datas a partir do que foi confirmado e mantém quatro
  fungicidas. São as próximas etapas.

## Consequências

- Sem rede, a resposta fica no aparelho de quem respondeu até sincronizar.
- Cronogramas antigos passam a aparecer como "Aguardando confirmação".
