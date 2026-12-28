# review-push

Push diário de avaliação na App Store. O cron chama a função com o header
`x-review-push-secret`. Não há JWT de usuário.

Deploy sem verificação JWT do gateway. A própria função confere
`x-review-push-secret`. Sem essa flag o gateway devolve 401 e nenhum push sai:

```bash
supabase functions deploy review-push --no-verify-jwt --project-ref pyoejhhkjlrjijiviryq
```

Segredos:

- `REVIEW_PUSH_SECRET`
- `APNS_KEY_ID`
- `APNS_TEAM_ID`
- `APNS_PRIVATE_KEY`
- `APNS_BUNDLE_ID`
- `APNS_USE_SANDBOX`
