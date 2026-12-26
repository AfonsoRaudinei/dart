# AGENTS.md — dashboard

## Bounded context

`dashboard/` consolida visões **derivadas** (somente leitura) e o adapter `LocationLookupAdapter` de `IUserLocationLookup`. O produto Map-First não tem “tela dashboard” separada do mapa.

O **Painel analítico** (`/painel`, `PainelScreen`; no app o nome visível é **"Resumo da lavoura"**) é um snapshot calculado na hora — **não é fonte de verdade** e **não persiste** agregados.

## Painel — regra de ouro

- **Derivado**: `PainelSnapshot` vem de `buildPainelSnapshot` + `loadPainelSnapshot`; janela móvel `kPainelWindowDays` (30 dias), ancorada em `DateTime.now()` no provider.
- **Somente leitura**: nenhum write, sync push, SQLite novo nem Supabase.
- **Sem dados inventados**: estado vazio e erro usam copy de próximo passo / `userFacingError`; zero KPI fictício.
- **Público**: item de menu só para **consultor**; rota **L1**. `/painel` abre o aviso; "Abrir o Painel" empilha a lista com `?lista=1`; o SmartButton volta lista → aviso → mapa.

### Camadas do código (painel)

| Camada | Arquivos |
|--------|----------|
| Modelos | `analytics/painel_models.dart` |
| Agregação pura | `analytics/painel_aggregate.dart` |
| Loader (contratos) | `analytics/painel_loader.dart` |
| Estado | `analytics/painel_providers.dart` (`painelSnapshotProvider`, `painelPeriodProvider`, `painelEvolutionProvider`) |
| Evolução (ADR-084) | `analytics/painel_evolution.dart`, `analytics/painel_evolution_loader.dart` — série de `core/domain/field_evolution_aggregate.dart` |
| UI | `presentation/painel_screen.dart`, `presentation/painel_evolution_section.dart`, `presentation/widgets/` (gráficos `fl_chart`) |

Testes: `test/modules/dashboard/painel_*`.

### Contratos que o painel **lê** (via `core/contracts/`)

| Contrato | Uso |
|----------|-----|
| `IClientLookup` | Lista clientes ativos; falha **bloqueia** leitura de ocorrências |
| `IOccurrenceRead` | Ocorrências por cliente (pragas, estádio, dano) |
| `IFieldLookup` | Talhões (listas com/sem visita, foco no mapa) |
| `IFarmLookup` | Nome da fazenda nas linhas de talhão (falha ignorada → `farmName` null) |
| `IVisitSessionLookup` | Visitas ativas + encerradas no período |
| `INdviLatestLookup` | Última imagem NDVI por talhão (lista de estádios) |
| `INdviSeriesLookup` | Histórico NDVI **só do cache local** para a evolução (ADR-084); falha ou ausência não derruba a série |

Wire dos providers de contrato: app/bootstrap existente — **não** importar `modules/consultoria`, `visitas`, `drawing` etc.

### Seis visões (escopo fechado)

1. Pressão de pragas (doença / insetos / daninhas)
2. Estádio fenológico (das ocorrências)
3. Visitas (tipos da agenda espelhados na sessão)
4. Camadas do mapa (**rótulos** de basemap em `core/domain` — não altera layer ativa)
5. Áreas com dano (`severidade` / `incidência` no JSON, slider **≥ 2**)
6. Áreas sem visita no período

Talhões do cliente: pelo `clientId` do desenho, pela fazenda ou pelo `fieldId` da ocorrência. Ocorrência sem `fieldId` é ligada **em memória** ao menor talhão do cliente que contém o pino — o Painel não grava.

Atalho para Relatórios: o resumo de um cliente tem "Ver relatórios deste cliente" → `context.push` em `/consultoria/relatorios?clienteId=…` (o voltar do SmartButton retorna ao resumo) (só navegação; o Painel não importa `consultoria`). Painel = visão derivada de leitura; Relatórios = documento persistido e publicável — não fundir.

Deep link: talhão com bbox → `context.go` em `/map?modo=foco&lat=…&lng=…`.

### Evolução da lavoura (ADR-084)

- Período escolhido na tela (7 · 30 · 90 dias · safra), em `painelPeriodProvider` (autoDispose, não persiste). Padrão 30 dias. Safra começa no plantio mais antigo do cliente; sem plantio, o chip fica desabilitado e a tela pede o plantio.
- Gráficos: pressão por semana (barras empilhadas + tendência contra o período anterior de mesmo tamanho), mapa de calor talhão × semana, linha do tempo do talhão (NDVI + ocorrências com estádio) e ritmo da safra (estádio observado × esperado pelo DAE, só soja com emergência).
- A série vem de `core/domain` — a mesma que os Relatórios desenham. As seis visões acima continuam na janela fixa de 30 dias.
- Sem dado = mensagem de próximo passo; nada interpolado.

### Fora de escopo (não implementar no painel sem ADR)

- Clima, radar, previsão, “sem aplicação”, estoque, carteira comercial, relatórios HTML/PDF
- NDVI além da leitura: buscar no satélite, baixar imagem ou gravar cache (o painel só lê o cache local — ADR-084)
- Persistência, migrations, `core/database/`
- Chrome do mapa, sheets globais, `ui/screens/map/`, `ui/components/map/`
- `drawing/`, `agenda/` (domínio direto), alteração de ocorrência ou visita
- Rotas além de `/painel` já registrada; sub-rotas sob `/map`

## Localização

- GNSS (`LocationService`, `UserLocationFix`, settings, providers) vive em `lib/core/location/` (ADR-085).
- Este módulo só implementa `IUserLocationLookup` em `infra/location_lookup_adapter.dart`.
- Pode consumir `IUserLocationLookup` quando aplicável
- Não misturar KPI de localização com agregação do Painel

## Proibido

- Importar outros `modules/*` para montar o painel (só contratos em `core/contracts/`).
- Persistir snapshot ou cache de painel como se fosse entidade sincronizável.
- Criar regras de negócio que pertencem a consultoria, visitas ou agenda.

## Entrega (agentes)

O Painel foi entregue em **fases**, cada uma com branch `cursor/painel-<fase>-0625` e **PR próprio** (revisor em **DIFF**, `arch_check` Exit 0). Nenhuma fase deve tocar `drawing/`, `agenda/`, `core/database/`, `core/ui/sheets/`, `ui/screens/map/` nem `ui/components/map/`.

## Qualidade obrigatória

- Métricas derivadas em `analytics/`; UI só apresenta `PainelSnapshot`.
- `flutter analyze lib/modules/dashboard/`
- `./tool/arch_check.sh`
- `flutter test test/modules/dashboard/`