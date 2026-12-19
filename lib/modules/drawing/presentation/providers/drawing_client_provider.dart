import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/repositories/i_clients_repository.dart';
import '../../infra/clients/i_clients_repository_provider.dart';
import '../../../../core/session/session_controller.dart';
import '../../../../core/utils/app_logger.dart';

// =============================================================================
// STATE
// =============================================================================

/// Estado de clientes e fazendas para o módulo drawing.
///
/// Extraído de DrawingController conforme ADR-019.
/// Contém a pré-seleção Map-First (query param clienteId) que antes residia
/// no controller, causando rebuild desnecessário do estado de desenho.
class DrawingClientState {
  final List<Client> clients;
  final List<Farm> farms;

  /// ID pré-selecionado via query param `/map?clienteId=X` (Map-First flow).
  final String? preSelectedClientId;
  final String? preSelectedClientName;
  final String? preSelectedFarmId;
  final String? preSelectedFarmName;

  final bool isLoadingClients;
  final bool isLoadingFarms;

  const DrawingClientState({
    this.clients = const [],
    this.farms = const [],
    this.preSelectedClientId,
    this.preSelectedClientName,
    this.preSelectedFarmId,
    this.preSelectedFarmName,
    this.isLoadingClients = false,
    this.isLoadingFarms = false,
  });

  DrawingClientState copyWith({
    List<Client>? clients,
    List<Farm>? farms,
    String? preSelectedClientId,
    String? preSelectedClientName,
    String? preSelectedFarmId,
    String? preSelectedFarmName,
    bool clearPreSelected = false,
    bool clearPreSelectedFarm = false,
    bool clearPreSelectedClientName = false,
    bool? isLoadingClients,
    bool? isLoadingFarms,
  }) {
    final nextClientId = clearPreSelected
        ? null
        : (preSelectedClientId ?? this.preSelectedClientId);
    final clientIdChanged = nextClientId != this.preSelectedClientId;
    final incomingNameBlank =
        preSelectedClientName == null || preSelectedClientName.trim().isEmpty;
    // Id novo sem nome não herda o nome da conta anterior.
    // Com o mesmo id, nome null continua no ?? (clearPreSelectedClientName
    // é o único jeito explícito de zerar sem trocar o id).
    final dropClientName =
        clearPreSelected ||
        clearPreSelectedClientName ||
        (clientIdChanged && incomingNameBlank);

    return DrawingClientState(
      clients: clients ?? this.clients,
      farms: farms ?? this.farms,
      preSelectedClientId: nextClientId,
      preSelectedClientName: dropClientName
          ? null
          : (preSelectedClientName ?? this.preSelectedClientName),
      preSelectedFarmId: clearPreSelected || clearPreSelectedFarm
          ? null
          : (preSelectedFarmId ?? this.preSelectedFarmId),
      preSelectedFarmName: clearPreSelected || clearPreSelectedFarm
          ? null
          : (preSelectedFarmName ?? this.preSelectedFarmName),
      isLoadingClients: isLoadingClients ?? this.isLoadingClients,
      isLoadingFarms: isLoadingFarms ?? this.isLoadingFarms,
    );
  }
}

// =============================================================================
// NOTIFIER
// =============================================================================

/// Gerencia carregamento de clientes/fazendas e pré-seleção Map-First.
///
/// Responsabilidades:
/// - Carregar clientes via [IClientsRepository] (ADR-015)
/// - Carregar fazendas de um cliente selecionado
/// - Persistir pré-seleção originada de query param
/// - Criar nova fazenda e recarregar lista
///
/// Não conhece estado de desenho — DrawingController permanece independente.
class DrawingClientNotifier extends Notifier<DrawingClientState> {
  IClientsRepository get _repo => ref.read(drawingClientsRepositoryProvider);

  @override
  DrawingClientState build() => const DrawingClientState();

  // ---------------------------------------------------------------------------
  // CLIENTES
  // ---------------------------------------------------------------------------

  Future<void> loadClients() async {
    state = state.copyWith(isLoadingClients: true);
    try {
      final clients = await _repo.getClients();
      state = state.copyWith(clients: clients, isLoadingClients: false);
    } catch (e) {
      AppLogger.warning(
        'Erro ao carregar clientes',
        tag: 'DrawingClientNotifier',
        error: e,
      );
      state = state.copyWith(isLoadingClients: false);
    }
  }

  // ---------------------------------------------------------------------------
  // FAZENDAS
  // ---------------------------------------------------------------------------

  /// Última requisição de fazendas. Respostas atrasadas de outro cliente
  /// são descartadas — sem isso a lista do cliente anterior sobrescrevia a
  /// do cliente atual (fazenda "presa" no cliente errado).
  int _farmsRequestSeq = 0;

  Future<void> loadFarms(String clientId) async {
    final seq = ++_farmsRequestSeq;
    state = state.copyWith(farms: [], isLoadingFarms: true);
    try {
      final farms = await _repo.getFarms(clientId);
      if (seq != _farmsRequestSeq) return;
      state = state.copyWith(farms: farms, isLoadingFarms: false);
    } catch (e) {
      AppLogger.warning(
        'Erro ao carregar fazendas',
        tag: 'DrawingClientNotifier',
        error: e,
      );
      if (seq != _farmsRequestSeq) return;
      state = state.copyWith(isLoadingFarms: false);
    }
  }

  /// Limpa a lista de fazendas (cliente removido/trocado).
  void clearFarms() {
    _farmsRequestSeq++;
    state = state.copyWith(farms: const [], isLoadingFarms: false);
  }

  /// Remove só a pré-seleção Map-First (mantém clientes carregados).
  void clearPreSelection() {
    _farmsRequestSeq++;
    state = state.copyWith(
      clearPreSelected: true,
      farms: const [],
      isLoadingFarms: false,
    );
  }

  Future<Farm?> createFarm(
    String name,
    String clientId,
    String city,
    String farmState,
    double areaHa,
  ) async {
    try {
      final newFarm = Farm(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name,
        city: city,
        state: farmState,
        totalAreaHa: areaHa,
        fields: [],
      );
      await _repo.saveFarm(newFarm, clientId);
      await loadFarms(clientId);
      for (final farm in state.farms) {
        if (farm.id == newFarm.id) {
          return farm;
        }
      }
      return newFarm;
    } catch (e) {
      AppLogger.warning(
        'Erro ao criar fazenda',
        tag: 'DrawingClientNotifier',
        error: e,
      );
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // PRÉ-SELEÇÃO MAP-FIRST (query param clienteId)
  // ---------------------------------------------------------------------------

  /// Define o cliente pré-selecionado via query param e pré-carrega suas fazendas.
  /// Chamado por PrivateMapScreen ao receber `/map?clienteId=X`.
  void setClienteAtivo(
    String clientId, {
    String? clientName,
    String? farmId,
    String? farmName,
  }) {
    final idChanged = clientId != state.preSelectedClientId;
    final nameBlank = clientName == null || clientName.trim().isEmpty;
    state = state.copyWith(
      preSelectedClientId: clientId,
      preSelectedClientName: nameBlank ? null : clientName,
      preSelectedFarmId: farmId,
      preSelectedFarmName: farmName,
      clearPreSelectedFarm: farmId == null,
      clearPreSelectedClientName: idChanged && nameBlank,
    );
    loadFarms(clientId);
  }

  /// Zera clientes, fazendas e pré-seleção da sessão de desenho.
  void clearSessionContext() {
    state = const DrawingClientState();
  }
}

// =============================================================================
// PROVIDER
// =============================================================================

final drawingClientProvider = _createDrawingClientProvider();

NotifierProvider<DrawingClientNotifier, DrawingClientState>
_createDrawingClientProvider() {
  // Carregamento da biblioteca: o primeiro acesso ao provider registra o
  // logout. build() já devolve estado vazio — invalidate basta.
  SessionController.registerLogoutInvalidation(
    key: 'drawingClientProvider',
    invalidate: (ref) => ref.invalidate(drawingClientProvider),
  );
  return NotifierProvider<DrawingClientNotifier, DrawingClientState>(
    DrawingClientNotifier.new,
  );
}
