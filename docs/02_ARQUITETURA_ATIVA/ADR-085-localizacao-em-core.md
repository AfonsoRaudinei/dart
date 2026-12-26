# ADR-085 — Localização GNSS em `core/location/`

**Status:** Aceito · Dez/2026
**Módulos afetados:** `core/location`, `dashboard` (adapter), consumidores em `ui`, `drawing`, `visitas`, `agenda`, `marketing`, `public`
**Schema:** sem mudança (continua v65)

## Contexto

O stream GNSS do app (`LocationService`, `UserLocationFix`, perfis `LocationSettings`, `LocationState` e os providers Riverpod) vivia em `lib/modules/dashboard/`. Vários bounded contexts importavam esses arquivos direto do dashboard:

- mapa e chrome (`lib/ui/`)
- GPS Walk (`drawing`)
- geofence (`visitas`)
- check-in (`agenda`)
- case de marketing
- mapa público

Isso gerava imports entre módulos, congelados na allowlist da REGRA-MODULE-IMPORT-1. A localização do dispositivo é infraestrutura horizontal: o mesmo singleton serve mapa, caminhada, check-in e geofence. Não é regra de negócio do Painel.

`IUserLocationLookup` já existe em `core/contracts/` e devolve só `LatLng?`. Esse contrato continua sendo a leitura pontual para quem não precisa do stream. Não se cria um segundo contrato para o mesmo conceito.

## Decisão

Mover o conjunto GNSS, sem mudar comportamento, para `lib/core/location/`:

| Arquivo | Papel |
|---|---|
| `user_location_fix.dart` | DTO do fix (`UserLocationFix`) |
| `location_settings.dart` | Perfis GNSS e critérios de confiança |
| `location_state.dart` | Enum de disponibilidade do GPS |
| `location_service.dart` | Singleton do stream e leituras pontuais |
| `location_providers.dart` | Providers Riverpod do stream e do estado |

`core/location/` importa só pacotes (`geolocator`, `latlong2`, Riverpod) e `core/permissions/location_permission_gate.dart`. Não importa `lib/modules/`.

Permanece em `dashboard/`:

- `infra/location_lookup_adapter.dart` — implementação de `IUserLocationLookup`, registrada em `main.dart`

`LocationStateNotifier` continua na whitelist do ADR-044; só o caminho do arquivo muda.

As entradas da allowlist de imports entre módulos que apontavam para o conjunto GNSS saem da lista (a catraca só diminui).

## Consequências

- Módulos e `ui/` passam a importar `package:soloforte_app/core/location/...` ou o caminho relativo equivalente.
- `core/` continua sem conhecer módulos.
- Quem só precisa da última coordenada segue `IUserLocationLookup`.
- Quem precisa do stream, da precisão ou dos perfis GNSS usa `core/location/`.
