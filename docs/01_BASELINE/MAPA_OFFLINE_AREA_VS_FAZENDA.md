# Mapa offline — área visível × satélite da fazenda

**Trilha A2** · Dez/2026 · **Gate 0** (dois produtos, não fundir backend)  
**Público:** consultor em campo · suporte · engenharia  
**Tom:** `docs/UX_TOM_DE_VOZ.md` — frases curtas, você, próximo passo claro

---

## 1. Em uma frase

- **Área visível:** você baixa **o que está na tela agora** do mapa principal (útil sem cliente cadastrado).
- **Satélite da fazenda:** você baixa **só aquela propriedade**, a partir dos talhões desenhados (entrada na ficha do cliente).

Os dois usam o **mesmo cache de tiles** no aparelho, mas **bbox, camada e gatilho na UI são diferentes**. Não existe um botão único que faça os dois ao mesmo tempo.

---

## 2. Quando usar qual

| Situação | Use |
|---|---|
| Visita em região nova, sem fazenda no cadastro ainda | **Área visível** |
| Quer mapa de rua (`Mapa`) offline na região que está enquadrando | **Área visível** (camada ativa no toggle do topo) |
| Vai trabalhar offline **dentro de uma fazenda** já com talhões | **Baixar mapa** na ficha da fazenda |
| Precisa só **satélite** dos polígonos da propriedade | **Baixar mapa** (fazenda) |
| Já baixou antes e o tile está velho na área enquadrada | **Atualizar área** (só fluxo área visível) |

**Não use área visível** esperando cobrir automaticamente todas as fazendas do cliente — o bbox é o viewport, não os talhões.  
**Não use baixar fazenda** se ainda não há geometria de talhão — o app avisa que não há o que baixar.

---

## 3. Onde abrir no app

### Área visível (viewport)

1. Mapa principal (`/map`).
2. **Long-press** no botão **Camadas** na coluna direita → abre o sheet de camadas com foco offline (`MapOfflineStatusCard`).
3. Toque em **Baixar área** (ou **Atualizar área** se já coberto).
4. Opcional: ajuste zoom mín/máx no sheet de download → confirma.

Código de referência: `private_map_screen._downloadOfflineArea` · `showMapOfflineDownloadSheet` · `OfflineTileCacheService`.

### Satélite da fazenda

1. **Clientes** → cliente → **fazenda** → detalhe da fazenda.
2. Na seção de talhões, toque **Baixar mapa** (pode haver export na mesma linha).
3. Progresso em diálogo até concluir.

Código de referência: `farm_map_download.dart` · `downloadFarmSatelliteMap` · `FarmMapDownloadController`.

---

## 4. O que cada fluxo baixa

| | Área visível | Fazenda |
|---|---|---|
| **Bbox** | `MapController.camera.visibleBounds` | União dos talhões + padding (`buildFarmMapDownloadPlan`) |
| **Camada típica** | Camada **ativa** no mapa (Mapa / Satélite conforme toggle) | **Satélite** (`LayerType.satellite`) |
| **Precisa cadastro** | Não | Sim (talhões desenhados) |
| **Re-download** | **Atualizar área** (exclusivo deste fluxo) | Nova execução de **Baixar mapa** na fazenda |
| **Internet** | Obrigatória no momento do download | Idem |

Política de idade do tile e refresh de provedor: épico **Trilha A4** (`docs/04_AUDITORIAS/DIAGNOSTICO_SATELITE_CERRADO.md`) — fora do escopo do sheet de Camadas.

---

## 5. Mensagens que o usuário vê (referência)

| Contexto | Mensagem (resumo) |
|---|---|
| Offline, tentando baixar área | Sem internet — use área já baixada ou conecte para baixar a região visível |
| Offline, tentando baixar fazenda | Sem internet — conecte para baixar o mapa desta fazenda |
| Fazenda sem talhão | Nenhum talhão desenhado para baixar o mapa |
| Área já coberta | Pode usar sem internet; **Atualizar área** se quiser tiles mais novos |

---

## 6. Para produto e suporte

- **Gate 0:** não prometer “um download cobre tudo” nem unificar os botões sem ADR.
- **Trilha A1 (opcional):** uma linha no card offline do mapa apontando para a ficha da fazenda — copy + deep link, sem mudar cache.
- **Testes de regressão:** `map_layers_sheet_test.dart` (CTA Baixar área) · fluxos de fazenda nos testes de `farm_map_download*` quando existirem.

---

## 7. Referências

| Documento | Uso |
|---|---|
| `docs/02_ARQUITETURA_ATIVA/PLANO_POS_SHEET_CAMADAS_MAPA.md` §3 | Trilhas A/B/C |
| `docs/05_HISTORICO/AUDITORIA_SHEET_CAMADAS_2026-12-10.md` | RF4 / Gate 0 na Trilha 0 |
| `lib/modules/consultoria/clients/presentation/farm_map_download.dart` | Implementação fazenda |
| `lib/ui/screens/private_map_screen.dart` | Implementação área visível |