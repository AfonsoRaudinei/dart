/// Contrato neutro: NDVI Sentinel refinado (Ouro) sem acoplamento ndvi → planos.
abstract interface class INdviRefinedEntitlement {
  /// Nulo enquanto o plano não foi resolvido (carregando, erro ou sem sessão).
  /// Nulo não é "sem Ouro": o cache NDVI não pode ser trocado por causa dele.
  bool? get isNdviRefinedEnabled;
}
