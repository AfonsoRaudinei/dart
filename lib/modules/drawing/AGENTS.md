# AGENTS.md — drawing

## Bounded context

`drawing/` e o dominio geometrico: desenho, edicao, importacao KML/KMZ e persistencia de geometrias.

## Contratos e dependencias

- Pode consumir `core/contracts/IFarmLookup`, `IFieldLookup` e contratos de escrita de talhao quando documentados.
- A ponte autorizada para clientes fica em `drawing/infra/` via adapter, sem acoplamento de presentation.

## Proibido

- Importar `modules/consultoria` diretamente fora das excecoes documentadas.
- Misturar estado de desenho com estado global do mapa sem contrato claro.
- Persistir geometria com dados ficticios ou sem usuario.

## REGRA-AGENTE-DRAWINGS-1 (agentes — não usuarios do app)

Aplica a Cloud Agent, Grok, supervisor, executor e revisor. **Usuarios humanos** seguem o fluxo normal do app.

- Proibido gravar em `drawings` (SQLite, sync Supabase) **sem pedido explicito do Raudinei**
- Proibido reimportar KML/KMZ, clonar talhao ou “recriar o mapa” para testar NDVI ou sync
- Proibido `INSERT` / `UPDATE` em dados de producao
- Investigacao: somente leitura (`SELECT` read-only, inspecionar repo/local store no codigo)
- Testes: geometria so em `test/modules/drawing/` — nunca no banco do usuario

Fonte: `AGENTS.md` (raiz) · `.agent/AGENT_REGRAS.md`

## Colapso pós-load (Camada 3)

- `loadFeatures` **não** tombstona só por geometria igual (dedupe automático removido).
- `versaoAnteriorId` ainda desativa a versão anterior numa **edição** de geometria.
- Mesma pilha (`drawingGeometryDedupStackKey`: nome + cliente + tipo + geometria): todos ficam ativos; aviso `buildDuplicateStackNotice` + SnackBar no mapa.
- NDVI usa id visível (ADR-078).

## Guarda de geometria duplicada (save-time, Camada 2)

Antes de persistir desenho novo ou importação (`addFeature` / `addFeaturesFromGeometry`):

- Comparar `drawingGeometryIdentityKey` (tipo + `cliente_id` + geometria normalizada, **sem** nome) com talhões **ativos** em memória.
- Se já existir: não inserir; focar o existente e avisar na UI (`Esse contorno já está no mapa`).
- Import multi: pular partes duplicadas e listar ignorados.
- `duplicateSelectedFeatures` **não** passa pela guarda (geometria deslocada + ação explícita).

Domínio: `lib/modules/drawing/domain/drawing_geometry_identity.dart`.

## Qualidade obrigatoria

- Estado de desenho deve ser previsivel e testavel.
- I/O de arquivo deve passar por abstracoes/adapters.
- Testes esperados: `test/modules/drawing/`.
- Rodar `flutter analyze lib/modules/drawing/` e `./tool/arch_check.sh`.

## Markers de vertice no mapa (flutter_map 7)

Handles de vertice (sketch + edicao) em `presentation/widgets/drawing_edit_layer.dart`:

- Gota tip-up 56x78: `Marker.alignment = Alignment.bottomCenter` — o LatLng fica no **topo** do widget (ponta da gota / topo do hitbox).
- `MarkerLayer(rotate: true)` nos handles de sketch/edição — gota pendurada para baixo na tela quando a câmera gira (overlay de toque fica alinhado).
- Ponto idle (`_VertexIdleDot`): topo do circulo no vertice (y ≈ 0.5); centro em `size/2` — corpo inteiro dentro do hitbox 56×78 (`HitTestBehavior.opaque`).
- Label de segmento na edicao: `bottomCenter` + `padding top 4` — texto abaixo do midpoint.
- `Alignment.topCenter` desloca o vertice ~altura do marker acima do contorno (bug IPA poligono).
- Pins tip-down (marketing): `Alignment.topCenter` + `MarkerLayer(rotate: true)` — ver `lib/ui/components/map/widgets/isolated_marker_layers.dart`.
- Teste de ancoragem: `test/modules/drawing/drawing_edit_layer_test.dart` (`expectMarkerTopAnchorsLatLng`).

