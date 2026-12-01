import '../domain/client.dart';
import '../domain/enums/cultura_tipo.dart';
import 'client_list_filter_logic.dart';

/// Opção de filtro com a quantidade de clientes que a têm.
typedef ClientListFilterOption<T> = ({T value, int count});

/// O que vale a pena oferecer no filtro: só o que existe nos clientes. Uma
/// opção marcada continua na lista, mesmo zerada, para poder ser desmarcada.
class ClientListFilterOptions {
  const ClientListFilterOptions({
    required this.cities,
    required this.culturas,
    required this.areas,
  });

  final List<ClientListFilterOption<String>> cities;
  final List<ClientListFilterOption<CulturaTipo>> culturas;
  final List<ClientListFilterOption<ClientListAreaRange>> areas;

  bool get isEmpty => cities.isEmpty && culturas.isEmpty && areas.isEmpty;

  static ClientListFilterOptions of({
    required List<Client> clients,
    required Map<String, List<ClientListCulturaRow>> culturasByClientId,
    required ClientListAdvancedFilters draft,
  }) {
    List<ClientListCulturaRow> culturasOf(Client client) =>
        culturasByClientId[client.id] ?? const [];

    final cityKeys =
        {...distinctClientCityKeys(clients), ...draft.cityKeys}.toList()..sort(
          (a, b) => clientCityKeyLabel(a).compareTo(clientCityKeyLabel(b)),
        );

    return ClientListFilterOptions(
      cities: [
        for (final key in cityKeys)
          (
            value: key,
            count: clients.where((c) => clientCityKey(c) == key).length,
          ),
      ],
      culturas: [
        for (final tipo in CulturaTipo.values)
          if (tipo != CulturaTipo.outro)
            if ((
                  value: tipo,
                  count: clients
                      .where((c) => culturasOf(c).any((r) => r.tipo == tipo))
                      .length,
                )
                case final option
                when option.count > 0 || draft.culturas.contains(tipo))
              option,
      ],
      areas: [
        for (final range in ClientListAreaRange.values)
          if ((
                value: range,
                // A área conta só as culturas marcadas, como na lista.
                count: clients.where((client) {
                  final area = resolveAreaHaForFilter(
                    client: client,
                    advanced: draft,
                    culturas: culturasOf(client),
                  );
                  return area != null && areaHaMatchesRange(range, area);
                }).length,
              )
              case final option
              when option.count > 0 || draft.areaRange == range)
            option,
      ],
    );
  }
}

/// Texto do botão que aplica o filtro.
String clientListFilterResultLabel(int count) => switch (count) {
  0 => 'Nenhum cliente com estes filtros',
  1 => 'Ver 1 cliente',
  _ => 'Ver $count clientes',
};
