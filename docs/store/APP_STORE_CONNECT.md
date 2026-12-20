# App Store Connect — ficha da Fase 3

Respostas para colar no App Store Connect. Fonte oficial consultada em 8 de novembro de 2026: [Upcoming Requirements](https://developer.apple.com/news/upcoming-requirements/), [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/), [age ratings](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/), [DSA](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-compliance-information/).

O binário iOS é `com.soloforte.soloforteApp`, só iPhone (`TARGETED_DEVICE_FAMILY = 1`). A ficha tem de ser desse bundle. `com.soloforte.app` é o ID do Android.

Versão no `pubspec.yaml` da `main`: **1.41.0 (402)**. Na loja, a versão pública é **1.40.0** (build **383**). A versão **1.41.0** já existe no Connect, aprovada, em **PENDING_DEVELOPER_RELEASE**, com o build **387** selecionado e liberação manual. O build **402** está VALID no TestFlight e **não** pode ser anexado enquanto a 1.41.0 estiver nesse estado. Não liberar a 1.41.0 com o build 387.

As URLs abaixo só valem depois de publicar `docs/legal/github-pages/` (ver `PUBLICAR.md`).

---

## 1. App Information

| Campo | Valor |
|---|---|
| Name | SoloForte |
| Subtitle | Consultoria agrícola de campo |
| Primary language | Portuguese (Brazil) |
| Bundle ID | `com.soloforte.soloforteApp` |
| SKU | `soloforte-ios` |
| Primary category | Business |
| Secondary category | Productivity |
| Content rights | Yes. O mapa exibe tiles de terceiros (OpenStreetMap e provedores configurados no app), com atribuição no mapa. |

Subtitle tem 29 caracteres (limite 30).

---

## 2. URLs da versão (Portuguese Brazil)

| Campo | Valor |
|---|---|
| Privacy Policy URL | `https://afonsoraudinei.github.io/SoloForte-Pol-tica-de-Privacidade/` |
| Support URL | `https://afonsoraudinei.github.io/SoloForte-Pol-tica-de-Privacidade/suporte.html` |
| Marketing URL | deixar vazio |

---

## 3. Texto da versão 1.34.0

**Keywords** (84 caracteres):

```
agrícola,campo,consultoria,mapa,visitas,ocorrências,offline,fazenda,talhão,agronomia
```

**Description:** o bloco em `docs/store/METADADOS_LOJAS.md`.

**Promotional text:** deixar vazio.

**What's New:**

```
Consultoria agrícola de campo com mapa, visitas, ocorrências, fotos, áudio e sincronização offline.
```

**Copyright:** `2026 SoloForte`

**Price:** Free

### Compras no app (planos)

Só marque produtos na versão se o binário já inclui compra nativa (ver `main` pós PR #431).

- Guia completo: [`PUBLICACAO_COMPRA_LOJAS.md`](PUBLICACAO_COMPRA_LOJAS.md)
- IDs e copy: [`PRODUTOS_IAP_LOJAS.md`](PRODUTOS_IAP_LOJAS.md)
- Nota ao revisor: [`APP_STORE_MONETIZATION_REVIEW_NOTES.md`](../APP_STORE_MONETIZATION_REVIEW_NOTES.md)

Três assinaturas **não renováveis**: `soloforte_plano_bronze` (3 meses), `soloforte_plano_prata` (6 meses), `soloforte_plano_ouro` (12 meses). Associar à versão em revisão.

---

## 4. Classificação etária

App Information → Age Ratings → Set Up Age Ratings.

O app guarda o trabalho de campo da própria conta. Não há rede social, chat entre usuários, anúncio, navegação livre na web, jogo, aposta nem conteúdo adulto. O WebView abre relatório gerado pelo app, não um navegador.

**In-App Controls:** não marcar Parental Controls nem Age Assurance.

**Capabilities:**

| Item | Resposta |
|---|---|
| Unrestricted Web Access | Não |
| User-Generated Content | Não |
| Social Media | Não |
| Messaging and Chat | Não |
| Advertising | Não |

**Frequência de cada conteúdo** (Mature Themes, Medical or Wellness, Sexuality or Nudity, Violence, Chance-Based Activities): **None**.

**Age Categories and Override:** Not Applicable. Não marcar Made for Kids.

**Age Suitability URL:** a mesma URL da política de privacidade.

A política diz que o público é profissional, maior de 18 anos. Isso não é conteúdo 18+ na escala da Apple. A nota calculada esperada é **4+**. Não elevar a nota no override.

---

## 5. App Privacy

App Privacy → Get Started. Tracking: **No**.

Dados coletados, ligados à identidade, sem tracking, finalidade **App Functionality**:

| Tipo na ficha | O que é no SoloForte |
|---|---|
| Name | Nome da conta |
| Email Address | E-mail de login |
| Phone Number | Telefone digitado em cliente ou caso |
| User ID | Identificador da conta |
| Precise Location | GPS com o app aberto |
| Photos or Videos | Fotos de ocorrência, relatório e perfil |
| Audio Data | Áudio de até 30 segundos na ocorrência |
| Other User Content | Clientes, fazendas, talhões, visitas, ocorrências e relatórios |
| Customer Support | Mensagens de feedback |

Marcar **Purchase History**: compra de plano processada pela Apple; o app grava vigência em `user_plans` (sem dados de cartão no SoloForte).

Não marcar: Contacts, Health, Financial Info (sem cartão no app), Browsing History, Search History, Advertising Data, Crash Data, Product Interaction, Coarse Location, Sensitive Info.

Perguntas de cada tipo: collected, linked to the user, not used for tracking, purpose App Functionality.

---

## 6. Export compliance

Pergunta de criptografia não isenta: **No**.

O `Info.plist` já tem `ITSAppUsesNonExemptEncryption = false`. O app usa HTTPS comum.

---

## 7. Disponibilidade e DSA

Para esta primeira versão, disponibilidade **só Brasil**.

A Apple exige declarar o status de trader mesmo assim. Quem não distribui na União Europeia não atua como trader na App Store. Em Business → Agreements → Digital Services Act, marque **This is not a trader account**.

Se a disponibilidade incluir qualquer país da UE, a resposta muda para trader. Aí entram telefone, e-mail e endereço, com verificação. Esses dados não estão no repositório.

---

## 8. Screenshots

Obrigatório pelo menos um, no tamanho de iPhone com Dynamic Island, tela média:

- 1179 × 2556, ou
- 1206 × 2622

PNG ou JPG, sem transparência. iPad não entra: o alvo do app é só iPhone.

Telas, nesta ordem:

1. Mapa com talhão e posição
2. Visita de campo
3. Ocorrência com foto ou áudio
4. Clientes ou agenda
5. Configurações, com Excluir minha conta visível

Capturar no simulador iPhone 16 ou 17 (ou aparelho equivalente) já logado na conta de revisão. Não há screenshot de loja no repositório.

---

## 9. App Review Information

Sign-in required: **Yes**.

Credenciais: `docs/store/CONTA_DEMO_REVIEW.md`. A conta `review@soloforte.app` precisa existir no Supabase de produção, com e-mail confirmado, um cliente, uma fazenda e um talhão, antes do Submit.

Contact: `privacidade@soloforte.app`. O telefone é o do titular da conta Apple.

**Notes** (colar em inglês):

```
SoloForte is a field app for agricultural consultants. Sign in with the demo account.

After login the map opens. Allow location when prompted.
The round button at the bottom right opens Clientes, Agenda, Meu Plano and Configurações.
To record a field note: arm occurrence mode on the map, tap the map, and save.
Account deletion is in Configurações → Excluir minha conta. Please do not delete this demo account.

Plans are sold only with Apple In-App Purchase. There is no external checkout on iOS.
Open Meu Plano to see Bronze, Prata and Ouro with the price returned by the App Store.
A purchase or Restore Purchases grants the plan only after the receipt is validated on our server.
The demo account starts without a paid plan so the purchase flow can be tested.
The products are non-renewing: Bronze 3 months, Prata 6 months, Ouro 12 months.
IDs: soloforte_plano_bronze, soloforte_plano_prata, soloforte_plano_ouro.

The app is iPhone only. Location is used while the app is open.
```

Attachment: nenhum.

---

## 10. Ordem no Connect

1. Confirmar o app com bundle `com.soloforte.soloforteApp`.
2. Preencher seções 1 a 7.
3. Publicar as páginas HTML e testar as três URLs no navegador.
4. O IPA atual é `~/Desktop/soloforte_app_402.ipa` (`1.41.0+402`). Ele já foi enviado em 20/dez/2026 e está VALID no TestFlight. Export compliance do build: `usesNonExemptEncryption=false`.
5. A versão 1.41.0 no Connect está aprovada e aguarda liberação manual, ainda com o build 387. Não selecionar o 402 nesse estado: a Apple recusa a troca. Não apertar Release enquanto o build selecionado for o 387.
6. A conta de revisão e as notas de compra ficam na seção 9. Submit de um binário novo só depois de a versão editável apontar para o build certo.

Sem as páginas no ar, sem a conta de revisão e sem os screenshots, o Submit volta.
