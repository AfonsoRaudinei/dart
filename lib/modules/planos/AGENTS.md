# AGENTS.md — planos

## Bounded context

`planos/` e o modulo de monetizacao: planos pagos, pagamentos, indicacoes e status de assinatura.

## Contratos e dependencias

- Pode usar Supabase e servicos neutros de `core/`.
- `marketing/` pode depender de `planos/` para verificar plano ativo.
- `map/` pode depender de `planos/` para exibicao de badge.
- `settings/` nao importa `planos/`: le `reportBrandingEntitlementProvider` (core), registrado em `main.dart` pelo adapter `report_branding_entitlement_adapter.dart`.

## Proibido

- Importar qualquer modulo de dominio (`consultoria`, `drawing`, `agenda`, `marketing`, `visitas`, `carteira`).
- Misturar regra financeira com UI sem camada de dominio/data.
- Simular pagamento real com dado ficticio.

## Cache local (Adendo 1)

`PlanoLocalCache` persiste o último `UserPlan` verificado online em
`PreferencesService` (não SQLite), namespaced por `userId`, com TTL de 24h.
`planoAtivoProvider` usa esse cache em falhas não-auth (offline / timeout).
`AuthException` nunca serve cache.

## Pagamento (Adendo 2)

Compra in-app é só StoreKit ou Play Billing. Prazos: Bronze 3 meses, Prata 6 meses, Ouro 12 meses. IDs `soloforte_plano_bronze`, `soloforte_plano_prata`, `soloforte_plano_ouro`. A tela mostra preço só quando a loja devolve o produto. `loja-verificar-compra` grava `user_plans`; o cliente não concede plano. `MercadoPagoService` recusa iOS e Android. Publicar o binário iOS antes do Android.

## Qualidade obrigatoria

- Fluxos financeiros devem ter estados explicitos: pendente, confirmado, erro/cancelado.
- Dados remotos devem tratar falha e idempotencia.
- Rodar `flutter analyze lib/modules/planos/` e `./tool/arch_check.sh`.

## Marca nos relatorios (Adendo 3)

Logo, nome e arte da faixa do topo no HTML, PDF e PPT so em plano pago (Bronze, Prata ou Ouro) ativo e nao vencido, ou admin. Gratuito ou vencido: tela Meu Logo bloqueada e relatorio com a marca SoloForte. A marca salva nao e apagada. Detalhe em `docs/02_ARQUITETURA_ATIVA/ADR-012-MODULO-PLANOS.md`, Adendo 3.
