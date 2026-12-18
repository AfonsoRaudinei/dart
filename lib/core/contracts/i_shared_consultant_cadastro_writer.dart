/// Pacote lido no vínculo para copiar o cadastro na conta de quem recebe.
class SharedConsultantCadastroPayload {
  const SharedConsultantCadastroPayload({
    required this.sourceClientId,
    required this.sourceConsultorUserId,
    required this.receiverUserId,
    required this.client,
    this.sharedByName,
    this.linkId,
    this.shareFarms = false,
    this.shareFields = false,
    this.shareOccurrences = false,
    this.shareReports = false,
    this.farms = const [],
    this.fields = const [],
    this.culturas = const [],
    this.drawings = const [],
    this.occurrences = const [],
    this.reports = const [],
  });

  final String sourceClientId;
  final String sourceConsultorUserId;
  final String receiverUserId;
  final String? sharedByName;
  final String? linkId;
  final bool shareFarms;
  final bool shareFields;
  final bool shareOccurrences;
  final bool shareReports;
  final Map<String, dynamic> client;
  final List<Map<String, dynamic>> farms;
  final List<Map<String, dynamic>> fields;
  final List<Map<String, dynamic>> culturas;
  final List<Map<String, dynamic>> drawings;
  final List<Map<String, dynamic>> occurrences;
  final List<Map<String, dynamic>> reports;
}

/// Aviso de origem. Sem nome: texto curto.
class SharedCadastroNotice {
  const SharedCadastroNotice({required this.localClientId, this.sharedByName});

  final String localClientId;
  final String? sharedByName;

  String get message {
    final name = sharedByName?.trim() ?? '';
    if (name.isEmpty) return 'Dados compartilhados.';
    return 'Dados compartilhados por $name.';
  }
}

/// Consultoria grava o cadastro copiado. Produtor e UI só falam por aqui.
abstract interface class ISharedConsultantCadastroWriter {
  /// Copia o cadastro. A mesma origem devolve o cliente já gravado.
  Future<String?> materialize(SharedConsultantCadastroPayload payload);

  Future<bool> alreadyMaterialized(String sourceClientId);

  Future<Set<String>> materializedSourceClientIds();

  Future<String?> localClientIdForSource(String sourceClientId);

  Future<SharedCadastroNotice?> noticeForLocalClient(String localClientId);

  /// Saiu do vínculo: o cadastro fica e o aviso some.
  Future<void> markLeft(String sourceClientId);
}
