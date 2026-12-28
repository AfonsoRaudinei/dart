# ADR-085 — Push de avaliação na App Store

**Status:** Proposto · Dez/2026
**Módulos afetados:** `core/release`, `core/session`, `core/services`, `map` (observer), `settings`, iOS
**Schema SQLite:** sem mudança (continua v65)

## Contexto

O pedido nativo (`SKStoreReviewController`) já sai no iOS depois de duas visitas
concluídas, no máximo uma vez por versão de marketing. A Apple ainda limita a
três vezes em 365 dias. Quem não avalia nesse momento some do radar.

## Decisão

- Continua o prompt nativo. O toque no push abre a ficha de escrever avaliação
  na App Store (`ExternalLinks.appStoreWriteReview`).
- No máximo um push a cada 90 dias, só iOS, só com 2 visitas concluídas, token
  APNs e 90 dias desde a última tentativa nativa, o último push e a última
  abertura da ficha.
- Tabela remota `user_review_prompts`. O app nunca grava `last_push_sent_at`.
- Edge `review-push` autentica com `x-review-push-secret`. Sem FCM, OneSignal
  ou push remoto Android.
- `review-push` deve ser publicada com `--no-verify-jwt`, porque o cron não
  tem JWT de usuário. A própria função confere `x-review-push-secret`. Sem
  essa flag o gateway devolve 401 e nenhum push sai.
- Reusa `user_push_devices` (ADR-071). Sem `ReviewService` novo.

## Fora

Não aplica a migration no banco live nesta entrega. Não altera `pin-push`.
