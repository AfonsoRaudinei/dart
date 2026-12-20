# App Store Connect — ficha da Fase 3

Respostas para colar no App Store Connect. Fonte oficial consultada em 8 de novembro de 2026: [Upcoming Requirements](https://developer.apple.com/news/upcoming-requirements/), [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/), [age ratings](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/), [DSA](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-compliance-information/).

O binário iOS é `com.soloforte.soloforteApp`, só iPhone (`TARGETED_DEVICE_FAMILY = 1`). A ficha tem de ser desse bundle. `com.soloforte.app` é o ID do Android.

Versão no `pubspec.yaml` da `main`: **1.41.0 (405)**. Na loja, a versão pública é **1.40.0** (build **383**). Em 20/dez/2026 a versão **1.41.0** foi rejeitada pelo desenvolvedor (estava aprovada no build **387**), o build **402** foi selecionado e a versão voltou para **WAITING_FOR_REVIEW**. O IPA **405** está arquivado e ainda não foi enviado ao App Store Connect. Liberação continua manual. Não liberar até a Apple aprovar de novo.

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

## 3. Texto da versão 1.41.0

Texto conferido na localização pt-BR da versão 1.41.0 em 20/dez/2026. `docs/store/METADADOS_LOJAS.md` ainda descreve a ficha antiga 1.34.0 e não é a fonte desta versão.

**Keywords** (99 caracteres):

```
agrícola,campo,consultoria,mapa,visitas,ocorrências,offline,fazenda,talhão,relatórios,agronomia,pdf
```

**Description:**

```
SoloForte nasceu para resolver um problema simples: quem trabalha no campo perde tempo preenchendo papel ou redigitando tudo quando volta pro escritório.

Com o app, você registra visitas, ocorrências e observações na hora, no talhão — mesmo sem internet. Quando o sinal volta, tudo sincroniza sozinho.

O QUE VOCÊ FAZ NO APP
• Abre o mapa técnico com talhões e camadas de satélite/terreno
• Registra visitas de campo com localização automática
• Marca ocorrências agronômicas — pragas, doenças, daninhas, deficiência nutricional, água — direto no ponto do talhão
• Gera relatórios em PDF para enviar ao cliente
• Cadastra clientes, fazendas e talhões
• Organiza a agenda de visitas e atividades

FUNCIONA OFFLINE DE VERDADE
Sem sinal no meio da lavoura? Sem problema. O SoloForte guarda tudo localmente e sincroniza em segundo plano assim que encontra internet, sem travar seu trabalho.

PARA QUEM É
Consultores, técnicos agrícolas, agrônomos e equipes de campo que precisam de um jeito rápido de registrar o que veem no talhão e transformar isso em relatório organizado.

SOBRE PRIVACIDADE
Usamos localização, fotos e dados de conta só para o app funcionar — nada de anúncios, nada de rastreamento entre outros apps. Você pode excluir sua conta e seus dados quando quiser, direto nas Configurações. Política de privacidade completa disponível no app.

TERMOS DE USO
Ao assinar um dos planos (Bronze, Prata ou Ouro), você concorda com os Termos de Uso padrão da Apple (EULA): https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

**Promotional text:** deixar vazio.

**What's New:**

```
Painel por cliente e talhão, com pressão, estádio, NDVI e visitas.
NDVI mais estável: a imagem permanece sem rede, e datas e legendas foram corrigidas.
No mapa, a câmera volta ao sair de outro módulo. Os pins de Resultado e Avaliação ficaram distintos.
Salvar talhão mostra com clareza o cliente e a fazenda.
A Avaliação aceita várias fotos e as ações ficaram em ícones.
Relatórios em PDF e PPTX mais estáveis.
O calendário do produtor mostra plantio, cultivar e ciclo.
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
| Product Interaction | Já aparece na ficha publicada e no `PrivacyInfo.xcprivacy` |
| Purchase History | Compra de plano processada pela Apple; o app grava vigência em `user_plans` (sem dados de cartão no SoloForte) |

Em 20/dez/2026 a ficha pública ainda não lista Audio Data, Customer Support nem Purchase History. Marcar os três em App Store Connect → App Privacy. A API oficial não altera essa ficha.

Não marcar: Contacts, Health, Financial Info (sem cartão no app), Browsing History, Search History, Advertising Data, Crash Data, Coarse Location, Sensitive Info.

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
5. O build **402** está selecionado na versão 1.41.0. What’s New e as notas de revisão foram atualizados em 20/dez/2026. A versão está em **WAITING_FOR_REVIEW**.
6. A conta de revisão e as notas de compra ficam na seção 9. Depois da aprovação, a liberação é manual.

Sem as páginas no ar, sem a conta de revisão e sem os screenshots, o Submit volta.
