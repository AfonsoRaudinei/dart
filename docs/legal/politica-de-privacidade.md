# Política de Privacidade — SoloForte App

**Última atualização:** 29 de dezembro de 2026  
**Controlador:** SoloForte  
**Contato LGPD:** raudyneyb@icloud.com  
**Página publicada:** `docs/legal/github-pages/index.html`

## 1. Dados que coletamos

- **Conta:** nome, e-mail e senha (hash no serviço de autenticação).
- **Localização precisa:** coordenadas com o app em uso, para mapa, visitas, talhões e ocorrências. A permissão pedida é a de uso com o app aberto.
- **Fotos:** imagens fotografadas ou escolhidas para ocorrências, relatórios e perfil.
- **Áudio:** gravação de até 30 segundos no ponto da ocorrência, sincronizada com a conta.
- **Dados agrícolas:** clientes, fazendas, talhões, visitas, ocorrências e relatórios inseridos pelo usuário.
- **Anotações de clima:** o texto de clima que você digita no relatório. O módulo de previsão do tempo foi retirado do app.
- **Telefone:** números digitados em cadastros de cliente ou caso.
- **Compra na loja:** identificador do produto, identificador da transação, loja (Apple ou Google), plano e vigência. O SoloForte não recebe número de cartão.
- **Dados técnicos:** preferências do app e cache offline no aparelho.
- **Feedback:** mensagens enviadas pelo app.
- **Visualizações de cases:** registramos quem abre um case publicado. Quem publicou o case vê o seu nome e a data, sem e-mail nem telefone. Sem login, usamos um identificador aleatório do aparelho, que o autor vê apenas como "não identificado".

## 2. Finalidade

Operação do aplicativo de consultoria agrícola em campo, incluindo uso offline, sincronização quando houver internet, imagem NDVI do talhão e liberação do plano comprado na loja.

## 3. Base legal (LGPD)

- Execução de contrato e procedimentos preliminares (cadastro, uso do app e plano contratado).
- Consentimento para localização, câmera, microfone, fotos e notificações locais.
- Legítimo interesse para segurança, prevenção a fraudes e melhoria do serviço.

## 4. Compartilhamento

Podemos utilizar:

- **Supabase** (autenticação, banco e arquivos da conta, inclusive fotos e áudio).
- **Provedores de mapa** (OpenStreetMap, Carto como mapa base quando a chave MapTiler não está no build, MapTiler em produção, ArcGIS quando a camada usa esse provedor e, na camada de satélite atualizado, INPE) — requisições de tiles, com o identificador técnico do app, sem o cadastro agrícola.
- **Sentinel Hub, Copernicus Data Space e Planet** — quando você abre o NDVI de um talhão, o servidor do SoloForte pede a imagem daquela área. Esses provedores recebem a geometria do talhão, sem o cadastro de clientes.
- **Apple e Google** — distribuição do aplicativo e cobrança da compra dentro do app. A loja processa o pagamento. O SoloForte recebe a confirmação da compra para liberar o plano na conta.

Não vendemos dados pessoais. O app cobra planos dentro do aplicativo, pela App Store ou pela Google Play, e não guarda número de cartão.

Esta versão não consulta um serviço de previsão do tempo e não envia a localização a um provedor de clima.

## 5. Retenção

- Dados de conta: enquanto a conta estiver ativa.
- Dados locais no dispositivo: a exclusão feita em Configurações apaga os dados locais da conta. No pedido só por e-mail, o que restar no aparelho sai ao apagar os dados do app ou desinstalar.
- Após exclusão de conta: a conta de acesso e os registros ligados a ela são apagados no servidor. Um registro só permanece se uma obrigação legal exigir a guarda.
- Visualizações de cases: os registros identificados são excluídos junto com a conta. Os não identificados não guardam nenhum dado da conta e permanecem enquanto o case existir.
- Histórico da compra: a Apple ou o Google guardam o comprovante da loja. Na conta SoloForte, o plano e a vigência saem junto com a exclusão da conta.

## 6. Seus direitos

Você pode solicitar acesso, correção, portabilidade, exclusão e revogação de consentimento pelo e-mail **raudyneyb@icloud.com**. Buscamos responder em até **15 dias úteis**.

Também é possível **excluir a conta** em Configurações → Excluir minha conta, ou pela página `docs/legal/github-pages/exclusao-de-conta.html`.

## 7. Segurança

Utilizamos HTTPS, armazenamento seguro de sessão no dispositivo e controles de acesso no backend.

## 8. Crianças

O app não é destinado a menores de 18 anos.

## 9. Alterações

Publicaremos a versão atualizada desta política neste endereço.
