# ADR-012 — Módulo `planos/` — Sistema de Planos, Pagamentos e Indicações

**Data:** 28/02/2026  
**Status:** APROVADO — base para implementação  
**Autor:** Engenheiro Sênior SoloForte  
**Referência PRD:** PRD-Planos-v2.0  
**Baseline afetada:** `ARCH_BASELINE_v1.1_SCORE_90.md` → deve ser atualizada após aprovação  

---

## 1. CONTEXTO

O SoloForte possui um módulo de marketing cases (`marketing/`) que exige um sistema de
autorização por plano pago. Atualmente não existe bounded context para planos, pagamentos
ou indicações. O PRD-Planos-v2.0 define as regras completas de negócio.

Este ADR formaliza a criação do bounded context `planos/` e seus acoplamentos autorizados.

---

## 2. DECISÃO

### 2.1 Criar bounded context `planos/`

Novo módulo em `lib/modules/planos/` com estrutura Clean Architecture:

```
lib/modules/planos/
├── domain/
│   ├── entities/
│   │   ├── user_plan.dart
│   │   └── referral.dart
│   └── enums/
│       ├── plano_tipo.dart        # bronze | prata | ouro
│       └── plano_origem.dart      # pagamento | indicacao
├── data/
│   ├── repositories/
│   │   ├── i_plano_repository.dart
│   │   └── plano_repository_impl.dart
│   └── services/
│       ├── mercadopago_service.dart
│       └── referral_service.dart
└── presentation/
    ├── providers/
    │   └── plano_providers.dart
    └── screens/
        ├── planos_screen.dart
        ├── pagamento_screen.dart
        ├── confirmacao_screen.dart
        ├── meu_plano_screen.dart
        └── indicacoes_screen.dart
```

### 2.2 Fronteiras de acoplamento

| De | Para | Status |
|---|---|---|
| `planos/` | qualquer outro módulo | ❌ PROIBIDO |
| `marketing/` | `planos/` | ✅ PERMITIDO — verificação de plano antes de publicar |
| `map/` (SideMenu) | `planos/` | ✅ PERMITIDO — exibição de badge no menu lateral |
| `planos/` | Supabase (remote) | ✅ PERMITIDO — fonte da verdade para planos |

`planos/` é folha na árvore de dependências. Não depende de nenhum outro módulo de domínio.

### 2.3 Rotas adicionadas ao `app_router.dart`

```
/planos                → PlanosScreen
/planos/pagamento      → PagamentoScreen
/planos/confirmacao    → ConfirmacaoScreen
/planos/meu-plano      → MeuPlanoScreen
/planos/indicacoes     → IndicacoesScreen
```

Todas as navegações usam `context.go()`. Nunca `context.pop()`.

### 2.4 Provider keepAlive

`planoAtivoProvider` declarado como `@Riverpod(keepAlive: true)` — o status do plano
deve sobreviver ao dispose de telas para que `marketing/` e `map/` possam consultá-lo
sem re-fetch.

---

## 3. CONTRATO DE DADOS

### Entidade `UserPlan`

```dart
class UserPlan {
  final String id;
  final String userId;
  final PlanoTipo plano;         // bronze | prata | ouro
  final PlanoOrigem origem;      // pagamento | indicacao
  final bool ativo;
  final DateTime iniciouEm;
  final DateTime expiraEm;
  final String? paymentId;       // null se origem == indicacao
  final DateTime criadoEm;
}
```

### Entidade `Referral`

```dart
class Referral {
  final String id;
  final String referrerId;
  final String referredId;
  final String code;
  final ReferralStatus status;   // pendente | validada | expirada
  final DateTime criadoEm;
  final DateTime? validadoEm;
  final DateTime expiraEm;       // criadoEm + 30 dias
}
```

### Enums

```dart
enum PlanoTipo { bronze, prata, ouro }
enum PlanoOrigem { pagamento, indicacao }
enum ReferralStatus { pendente, validada, expirada }
```

### Interface de repositório

```dart
abstract class IPlanoRepository {
  Future<UserPlan?> getPlanoAtivo(String userId);
  Future<List<Referral>> getReferrals(String referrerId);
  Stream<UserPlan?> watchPlanoAtivo(String userId);  // Supabase Realtime
}
```

**Fonte da verdade:** Supabase (remoto). Sem cache SQLite / `database_helper` para planos.
Cache de leitura em `PreferencesService` com TTL 24h — ver **Adendo 1**.
~~Online-only / “Sem cache SQLite” como bloqueio de publicação~~ — substituído pelo Adendo 1.

---

## 4. SCHEMA SUPABASE

```sql
-- Planos ativos
CREATE TABLE user_plans (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES auth.users(id),
  plano         TEXT NOT NULL CHECK (plano IN ('bronze','prata','ouro')),
  origem        TEXT NOT NULL CHECK (origem IN ('pagamento','indicacao')),
  ativo         BOOLEAN NOT NULL DEFAULT true,
  iniciou_em    TIMESTAMPTZ NOT NULL DEFAULT now(),
  expira_em     TIMESTAMPTZ NOT NULL,
  payment_id    TEXT,
  criado_em     TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE user_plans ENABLE ROW LEVEL SECURITY;
CREATE POLICY "user sees own plan" ON user_plans
  FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Códigos de indicação
CREATE TABLE referral_codes (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id               UUID NOT NULL REFERENCES auth.users(id) UNIQUE,
  code                  TEXT NOT NULL UNIQUE,
  indicacoes_validadas  INT NOT NULL DEFAULT 0,
  criado_em             TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Registro de indicações
CREATE TABLE referrals (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_id     UUID NOT NULL REFERENCES auth.users(id),
  referred_id     UUID NOT NULL REFERENCES auth.users(id),
  code            TEXT NOT NULL,
  status          TEXT NOT NULL DEFAULT 'pendente'
                  CHECK (status IN ('pendente','validada','expirada')),
  criado_em       TIMESTAMPTZ NOT NULL DEFAULT now(),
  validado_em     TIMESTAMPTZ,
  expira_em       TIMESTAMPTZ NOT NULL
);
```

---

## 5. GATEWAY DE PAGAMENTO

**Vigente no app:** Adendo 2. O binário não cobra por Mercado Pago. A seção abaixo descreve o gateway que permanece no repositório, fora do funil de compra.

**Provedor (repositório, inativo no app):** Mercado Pago  
**Métodos:** PIX (aprovação instantânea) + Cartão crédito/débito  
**Integração:** Edge Functions `mercadopago-criar-preferencia` e `mercadopago-webhook` (sem SDK Flutter)  

### Edge Function: `mercadopago-webhook`

```
POST /functions/v1/mercadopago-webhook
  → valida assinatura HMAC
  → se approved → ativa user_plans + verifica indicação + verifica upgrade
  → se rejected → push notificação de falha
```

### pg_cron — expiração diária

```sql
-- Roda 00:00 UTC diariamente
SELECT cron.schedule('expire-plans', '0 0 * * *', $$
  UPDATE user_plans SET ativo = false
  WHERE ativo = true AND expira_em < now();
$$);
```

---

## 6. LÓGICA DE UPGRADE POR INDICAÇÕES

```
Bronze (indicacoes_validadas >= 5):
  → plano = 'prata', expira_em = now() + interval '5 months'
  → indicacoes_validadas = 0
  → push: upgrade para Prata

Prata (indicacoes_validadas >= 10):
  → plano = 'ouro', expira_em = now() + interval '8 months'
  → indicacoes_validadas = 0
  → push: upgrade para Ouro
```

**Regras da cadeia:**
- Bronze pago = ponto de entrada obrigatório (sem Bronze, sem indicações)
- Bronze → Ouro direto por indicações: ❌ NÃO EXISTE
- Indicações do Bronze NÃO acumulam para Prata (reseta ao subir)
- Indicação válida = cadastro com código + pagamento de qualquer plano em até 30 dias

---

## 7. INTEGRAÇÃO COM `marketing/`

Ao tentar publicar um case, `marketing/` consulta `planoAtivoProvider`:

```dart
// Em marketing/ — verificação antes de abrir NovoCaseSheet
final plano = ref.watch(planoAtivoProvider);

if (plano == null) {
  // sem plano → bottom sheet de bloqueio → /planos
} else if (casesAtivos >= plano.limiteCases) {
  // limite atingido → bottom sheet de upgrade ou limite Ouro
} else {
  // abre NovoCaseSheet normalmente
}
```

Limites por plano (implementado em `UserPlan.limiteCases`):
- Bronze: 3 cases ativos no mapa
- Prata: 5 cases ativos no mapa
- Ouro: ilimitado
- Admin: ilimitado (independente do plano)

---

## 8. INTEGRAÇÃO COM `map/` (SideMenu)

O SideMenu adiciona dois itens condicionais:

```
🏅 Meu Plano    Bronze · 47 dias restantes   (sempre visível se autenticado)
👥 Indicações   3/5 para Prata               (visível só em Bronze ou Prata ativo)
```

Estados do item "Meu Plano":
- Sem plano: "Sem plano · Publicar cases" → `/planos`
- Ativo: "Bronze · 47 dias restantes"
- Expirando (≤7 dias): texto vermelho "⚠️ Expira em 3 dias"
- Expirado: "Plano expirado · Renovar" → `/planos`

---

## 9. NOTIFICAÇÕES PUSH

| Gatilho | Mensagem |
|---|---|
| 7 dias antes | "Seu plano expira em 7 dias" |
| 1 dia antes | "Seu plano expira amanhã" |
| No dia | "Seu plano expirou — seus cases saíram do mapa" |
| Upgrade Prata | "Parabéns! Você ganhou Prata por 5 indicações!" |
| Upgrade Ouro | "Parabéns! Você ganhou Ouro por 10 indicações!" |
| Pagamento rejeitado | "Pagamento não aprovado. Tente novamente." |

---

## 10. REGRAS DE VISIBILIDADE DE PINS

| Plano | Cases ativos no mapa (`limiteCases`) | Visível sem login |
|---|---|---|
| Bronze | 3 | Não |
| Prata | 5 | Não |
| Ouro | Ilimitado | Sim |
| Admin | Ilimitado | Sim |

Ao expirar: pins somem do mapa imediatamente. Cases permanecem no banco.  
Ao reativar: pins voltam imediatamente após confirmação de pagamento.  
Períodos não acumulam — novo período começa do zero.

---

## 11. ESTADO RIVERPOD

```dart
// keepAlive — consultado por marketing/ e map/ sem re-fetch
@Riverpod(keepAlive: true)
Future<UserPlan?> planoAtivo(PlanoAtivoRef ref) async { ... }

// autoDispose — usado apenas nas telas de planos/
@riverpod
Future<List<Referral>> referrals(ReferralsRef ref) async { ... }

@riverpod
Future<ReferralCode?> meuCodigoIndicacao(MeuCodigoIndicacaoRef ref) async { ... }
```

---

## 12. ORDEM DE EXECUÇÃO

```
PASSO 1  → Supabase: tabelas user_plans + referral_codes + referrals + RLS + pg_cron
PASSO 2  → Edge Function: mercadopago-webhook
PASSO 3  → Domínio: entidades + enums + IPlanoRepository em planos/domain/
PASSO 4  → Data: PlanoRepositoryImpl + MercadoPagoService + ReferralService
PASSO 5  → Providers: planoAtivoProvider (keepAlive) + autoDispose providers
PASSO 6  → Telas: /planos, /pagamento, /confirmacao, /meu-plano, /indicacoes
PASSO 7  → app_router.dart: registrar 5 rotas novas
PASSO 8  → SideMenu (map/): adicionar "Meu Plano" e "Indicações"
PASSO 9  → Integração marketing/: bloquear publicação sem plano
PASSO 10 → Notificações push de expiração
```

---

## 13. CHECKLIST PRÉ-IMPLEMENTAÇÃO

```
[x] Lido: 00_INDEX_OFICIAL.md
[x] Lido: ARCH_BASELINE_v1.1_SCORE_90.md
[x] Lido: bounded_contexts.md
[x] Módulo afetado declarado: planos/ (NOVO)
[x] Altera contrato de interface? SIM → IPlanoRepository criada
[x] Altera fronteira entre módulos? SIM → marketing/ e map/ dependem de planos/
[x] ADR criado: ADR-012-MODULO-PLANOS.md ← este documento
[ ] Executar: tool/arch_check.sh → deve passar
[ ] Atualizar: ARCH_BASELINE_v1.1_SCORE_90.md (Seção 4 — Bounded Contexts)
[ ] Atualizar: bounded_contexts.md (adicionar planos/ + novos acoplamentos)
[ ] Atualizar: 00_INDEX_OFICIAL.md
```

---

## 14. VALIDAÇÃO FINAL (OBRIGATÓRIA APÓS CADA PASSO)

| Verificação | Esperado |
|---|---|
| Dashboard alterado? | NÃO |
| Módulos existentes alterados internamente? | NÃO (apenas imports em marketing/ e map/) |
| Navegação Map-First quebrada? | NÃO — apenas context.go() |
| Tema alterado? | NÃO |
| Contrato de módulos existentes alterado? | NÃO — apenas dependências adicionadas |
| Apenas planos/ + pontos de integração afetados? | SIM |

Se qualquer resposta divergir → rollback parcial do passo.

---

## 15. FORA DO ESCOPO DESTE ADR

- Painel admin para gerenciar planos manualmente
- Reembolso automático
- Plano corporativo (múltiplos usuários)
- Acúmulo de períodos ao renovar antes de expirar
- Upgrade Bronze → Ouro direto por indicações

---

## 16. CONSEQUÊNCIAS

**Positivas:**
- Monetização do app via marketing cases sem cobrar pelo core
- Sistema de indicações como crescimento orgânico
- Bounded context limpo — planos/ é folha, não polui outros módulos

**Negativas / Riscos:**
- `marketing/` passa a depender de `planos/` — acoplamento novo e explícito (mitigado pelo PRD)
- ~~Publicar cases é online-only — usuários sem rede não podem publicar~~ — ver **Adendo 1**: offline permitido com cache `UserPlan` válido (TTL 24h); sem cache, a publicação é bloqueada até reconectar
- Webhook Mercado Pago requer endpoint público — configuração de segurança HMAC obrigatória

**Classificação de risco:** MÉDIO  
Motivo: Novo bounded context com acoplamentos em módulos existentes (`marketing/` e `map/`).
Não quebra contratos existentes — apenas adiciona dependências.

---

---

## ADENDO 1 — Cache local `UserPlan` (TTL 24h)

**Data:** 05/09/2026  
**Status:** APROVADO  
**Motivação:** pins de marketing devem funcionar offline quando o plano foi verificado online nas últimas 24h (mesmo espírito das ocorrências). Supabase permanece a fonte da verdade.

### Decisão

- **Não** é cache SQLite / `database_helper`. Sem mudança de schema.
- Persistência: `PreferencesService` (`SharedPreferences`), namespaced por `userId`:
  - `plano_cache_v1_$userId` — JSON de `UserPlan.toJson()`
  - `plano_cache_v1_${userId}_verified_at` — epoch millis da última verificação online
- TTL = **24 horas** a partir da última verificação remota bem-sucedida.
- Serviço: `PlanoLocalCache` em `planos/data/services/`. Fora de `IPlanoRepository`.
- `planoAtivoProvider` (`Future<UserPlan>`, nunca null):
  1. tenta `IPlanoRepository.getPlanoAtivo` (Supabase)
  2. sucesso → grava cache e retorna o plano
  3. `AuthException` → rethrow (sessão/RLS **não** é offline; nunca serve cache)
  4. demais erros (offline, timeout, HTTP) → se o cache ainda é válido, loga warning e retorna o plano em cache; senão lança `PlanoCacheUnavailableException`
- UI Map-First (`novo_case_modal_launcher.dart`): `PlanoCacheUnavailableException` exibe a mensagem de 24h, distinta de “Sem conexão. Não foi possível verificar seu plano.”
- Reconexão (`marketing_providers.dart`): invalida `planoAtivoProvider`, depois `reconcileOfflinePublishes(UserPlan)`, **depois** `retryPendingCases()`:
  - plano expirado/inativo (`UserPlan.ocultaPinsMarketingNoMapa`) → **não** demote status; pins ficam ocultos só na leitura do mapa (`publishedCasesProvider` / `IsolatedMarketingMarkersLayer`)
  - se publicados ativos > `plano.limiteCases` → demote os `pending_sync` mais novos até caber via `saveAsDraft` (nunca hard-delete); published já `synced` permanecem
  - só então o retry sobe o que restou como `pending_sync`
- `planos/` não importa connectivity; `marketing/` pode importar `planos/` (já autorizado neste ADR).

### Limites de cases (código vigente)

Fonte: `UserPlan.limiteCases` em `lib/modules/planos/domain/entities/user_plan.dart`:

- Bronze: 3
- Prata: 5
- Ouro: ilimitado (`999999`)
- Admin: ilimitado (`999999`)

Seções 7 e 10 deste ADR foram alinhadas a esses valores (Set/2026). Pins offline respeitam o mesmo limite via cache + contagem local de `pending_sync`.

### Consequência

Usuário com plano verificado online nas últimas 24h pode publicar pin de marketing sem rede. Sem verificação no TTL, a publicação é recusada até reconectar. Ao voltar a rede, pins `pending_sync` são reconciliados com o plano vigente.

---

## ADENDO 2 — Pagamento nativo nas lojas

**Data:** 08/11/2026  
**Status:** APROVADO  
**Motivação:** plano digital que libera função dentro do app só pode ser cobrado no binário pela loja (StoreKit no iOS, Play Billing no Android). A taxa é a da loja. Checkout Mercado Pago, link ou WebView dentro do app fica fora do funil.

### Decisão

- Compra in-app, quando existir, é só compra nativa da loja. O app não escolhe PIX nem cartão.
- Prazo fixo, sem renovação automática. A validade continua em `user_plans.expira_em`.
- Catálogo publicado (o preço cobrado é o cadastrado na loja, não um número fixo no app). Prazos 5 e 8 meses não existem em assinatura não renovável da Apple; a ficha usa 3, 6 e 12 meses:

| Plano | Prazo | Referência BRL (cadastro loja) | ID do produto |
|---|---|---|---|
| Bronze | 3 meses | R$ 90,00 | `soloforte_plano_bronze` |
| Prata | 6 meses | R$ 300,00 | `soloforte_plano_prata` |
| Ouro | 12 meses | R$ 960,00 | `soloforte_plano_ouro` |

Valores detalhados e legado Mercado Pago: `docs/case.md` · operacional IAP: `docs/store/PRODUTOS_IAP_LOJAS.md`.

- Apple: assinatura não renovável, no app `com.soloforte.soloforteApp`. Google: produto único consumível, no app `com.soloforte.app`, para permitir nova compra quando o prazo acabar.
- `origem = pagamento` e o id da transação da loja só entram em `user_plans` depois que a Edge `loja-verificar-compra` validar o recibo com service role. O cliente não concede plano. A mesma transação não gera segundo insert.
- Indicação só valida depois dessa gravação. Upgrade por indicação nesse fluxo usa 6 meses (Prata) e 12 meses (Ouro). O webhook Mercado Pago não é o funil do app.
- Edge Functions `mercadopago-*` permanecem no repositório. `MercadoPagoService.criarPreferenciaPagamento` recusa iOS e Android antes de invocar a Edge.
- A tela `/planos` mostra preço e compra só com o produto devolvido pela loja. Sem produto, não há preço nem botão. Há restauração de compras quando a loja está disponível.
- `/planos/pagamento` e `/planos/confirmacao` não abrem checkout externo.
- Sem os segredos da App Store Server API ou da Play Developer API, a Edge responde erro e não grava plano.
- Publicar o binário iOS primeiro. O Android usa o mesmo código e só deve ser enviado à Play depois do iOS em revisão.

### Consequência

A taxa de venda in-app fica com a Apple ou com a Google. Mercado Pago não é o meio de pagamento do aplicativo. O plano ativo continua sendo lido de `user_plans`; a concessão nova só ocorre na Edge, depois do recibo.

---

## ADENDO 3 — Marca própria nos relatórios só no plano pago

**Data:** 29/12/2026  
**Status:** APROVADO  
**Motivação:** personalizar o relatório com a marca do emissor (logo, nome e arte da faixa do topo) é vantagem de plano pago, igual aos cases de marketing e ao NDVI refinado.

### Decisão

| Conta | Tela **Meu Logo** | HTML, PDF e capa do PPT |
|---|---|---|
| Gratuito (`UserPlan.free`) | Bloqueada: aviso "planos pagos" e botão **Ver planos** (`/planos/meu-plano`) | Faixa laranja padrão, sem logo do emissor |
| Bronze, Prata ou Ouro ativo e não vencido | Liberada: logo, nome, arte da faixa, corte e selo | Arte do emissor na faixa e logo no selo (ou no timbre) |
| Plano vencido ou inativo | Bloqueada, com aviso de que a marca salva volta com o plano | Marca padrão SoloForte |
| Admin | Liberada | Marca do emissor |
| Plano ainda não lido | "Conferindo seu plano…", sem editar | Último valor conhecido; no primeiro boot, padrão |

- A marca salva **não é apagada** quando o plano acaba. Fica no aparelho e no bucket `report-branding` e volta a sair quando o plano volta.
- O rodapé com a marca SoloForte ("Baixe o SoloForte") sai sempre, em qualquer plano.
- Fronteira: `settings/` não importa `planos/`. O contrato neutro é `reportBrandingEntitlementProvider` (`lib/core/contracts/i_report_branding_entitlement_provider.dart`, `bool?`). O adapter `reportBrandingEntitlementForPlan` (`lib/modules/planos/infra/report_branding_entitlement_adapter.dart`) é registrado em `main.dart`.
- Os renderers de `core/html_templates/` leem `ReportBrandingAccess.allowed` (`report_branding_access.dart`), que o app atualiza a partir do contrato. Falso por padrão: sem plano lido, nada da marca do emissor entra no documento.
- Testes: `test/modules/planos/report_branding_entitlement_adapter_test.dart`, `test/modules/settings/report_branding_paid_gate_test.dart`, `test/core/html_templates/report_header_band_html_test.dart`.

### Consequência

Conta gratuita gera relatório normalmente, com a marca SoloForte. O bloqueio vale para a edição e para a saída: mesmo uma marca salva antes não aparece no HTML, no PDF nem no PPT sem plano pago.

---

*Este ADR é o ponto de entrada obrigatório para qualquer agente implementando o módulo `planos/` no SoloForte App.*
