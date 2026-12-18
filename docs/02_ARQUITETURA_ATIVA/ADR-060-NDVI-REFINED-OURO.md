# ADR-060 — NDVI Sentinel refinado (plano Ouro)

**Status:** Aceito  
**Data:** Nov/2026

## Contexto

Usuários Ouro devem receber NDVI Sentinel com catálogo mais rigoroso (nuvem < 30 %),
evalscript com faixa 0,2–0,4 distinta e metadados de cobertura real, sem custo Planet
adicional (mesma resolução 10 m).

## Decisão

1. Edge `ndvi-fetch`: JWT opcional; com usuário autenticado, consulta `user_plans`
   da **conta logada** (`plano=ouro`, `ativo=true`, `expira_em > now()`). Admin **não**
   habilita refinado. Talhão compartilhado (`share_fields`) não herda o Ouro do consultor.
2. Caminho `sentinel_refined` tentado antes do Sentinel padrão (80 %); falha cai no
   fluxo legado, não pula para Planet.
3. App: contrato `INdviRefinedEntitlement` em `core/contracts/`; adapter em `planos/`
   registrado no `main.dart`. Módulo `ndvi/` não importa `planos/`.
4. Cache NDVI: fingerprint `bbox|geometry|standard|refined` conforme entitlement.
5. UI/máscara: `sentinel_refined` com rótulo, pílulas 10 m e hint cobertura baixa;
   máscara verde inclui amarelo-esverdeado do colormap refinado.

## Consequências

- Upgrade Ouro invalida cache NDVI (tier no fingerprint).
- O entitlement e o cache usam o plano da conta logada. Produtor sem Ouro não recebe imagem refinada só porque o consultor do vínculo tem Ouro.
- Deploy Supabase obrigatório para `ndvi-fetch` com auth + evalscript refinado.

## Atualização (Dez/2026)

1. O catálogo do Ouro aceita nuvem < 80 %, como o padrão. Só a imagem refinada exige até 30 %. Data entre 30 % e 80 % usa o NDVI padrão (`sentinel`).
2. Imagem sem nenhum pixel no talhão não é entregue. Data pedida nessa situação responde `requested_date_unavailable`. Sem data pedida, a função passa para a próxima cena.
3. `available_dates` traz uma data a cada janela fixa de 5 dias, a de menor nuvem. Uma data fora da lista, mas com cena no catálogo, continua abrindo.
4. `requested_date_unavailable` só é usado quando o catálogo veio completo. Falha de rede, limite de uso ou página perdida devolve o motivo passageiro.
5. `ndvi_min`, `ndvi_max` e `ndvi_mean` vêm do NDVI de cada pixel (`sampleType: "UINT8"`), não da cor da imagem.
6. As cores e faixas das legendas do app ficam em `NdviColorClass`. `ndvi_fetch_contract_test.dart` falha se elas divergirem dos evalscripts.
