import '../carteira_potencial.dart';
import '../entities/categoria_global.dart';
import '../entities/cliente_categoria.dart';
import '../entities/carteira_safra.dart';
import '../entities/carteira_meta.dart';
import '../entities/carteira_lancamento.dart';
import '../entities/carteira_tipo_produto.dart';

/// Interface do repositório de carteira.
///
/// Cobre: categorias, config global, safras, metas e lançamentos.
/// ADR-022 — SoloForte
abstract class ICarteiraRepository {
  /// Vendido e perdido na unidade da categoria, calculados pelo potencial de
  /// cada produtor. Sem [clienteId], soma a carteira toda.
  Future<ResumoRealizado> getResumoRealizado({
    required String userId,
    required String safraId,
    required String categoriaId,
    String? clienteId,
  });

  // ── Categorias ──────────────────────────────────────────────────

  Future<List<CategoriaGlobal>> getCategorias(String userId);
  Future<void> saveCategoria(CategoriaGlobal categoria);
  Future<void> updateCategoria(CategoriaGlobal categoria);
  Future<void> desativarCategoria(String id);

  // ── Tipos de produto (unidades dinâmicas) ────────────────────────

  Future<List<CarteiraTipoProduto>> getTiposProduto(String userId);
  Future<void> saveTipoProduto(CarteiraTipoProduto tipo);
  Future<void> ensureTiposProdutoIniciais(String userId);
  Future<CarteiraTipoProduto> createTipoProdutoFromLabel({
    required String userId,
    required String label,
    bool converteSacasHa = false,
  });

  // ── ClienteCategoria (legado — retrocompat) ─────────────────────

  Future<List<ClienteCategoria>> getCategoriasDoCliente(
    String userId,
    String clienteId,
  );
  Future<List<ClienteCategoria>> getTodosRegistros(String userId);
  Future<void> upsertClienteCategoria(ClienteCategoria registro);
  Future<void> seedCategoriasIniciais(String userId);

  // ── Config global ───────────────────────────────────────────────

  Future<double> getValorGrao(String userId);
  Future<void> setValorGrao(String userId, double valor);

  // ── Safras ──────────────────────────────────────────────────────

  Future<List<CarteiraSafra>> getSafras(String userId);
  Future<CarteiraSafra?> getSafraAtiva(String userId);
  Future<void> saveSafra(CarteiraSafra safra);
  Future<void> ativarSafra(String safraId, String userId);

  /// Garante uma safra ativa — reativa a mais recente ou cria padrão.
  Future<CarteiraSafra> ensureSafraAtiva(String userId);

  // ── Metas ───────────────────────────────────────────────────────

  Future<List<CarteiraMeta>> getMetasBySafra(String safraId, String userId);
  Future<void> saveMeta(CarteiraMeta meta);
  Future<void> updateMeta(CarteiraMeta meta);

  // ── Lançamentos ─────────────────────────────────────────────────

  Future<List<CarteiraLancamento>> getLancamentos({
    required String userId,
    required String safraId,
    String? categoriaId,
    String? clienteId,
  });
  Future<void> saveLancamento(CarteiraLancamento lancamento);

  /// Soft-delete (ADR-051): preenche `deleted_at` e `sync_status=pending_sync`.
  /// Hard delete de lançamento é proibido.
  Future<void> deleteLancamento(String id, String userId);

  // ── Cálculos ────────────────────────────────────────────────────

  /// Soma de quantidade de todos os lançamentos de uma categoria numa safra.
  Future<double> getRealizadoBySafraCategoria(
    String safraId,
    String categoriaId,
    String userId,
  );

  /// Soma de quantidade dos lançamentos de um cliente, categoria e safra.
  Future<double> getRealizadoByClienteCategoriaSafra(
    String clienteId,
    String categoriaId,
    String safraId,
    String userId,
  );

  /// Soma de closed_percent por cliente+categoria na safra [safraId] (ADR-029).
  Future<double> getClosedPercentByClienteCategoria(
    String clienteId,
    String categoriaId,
    String userId,
    String safraId,
  );

  /// Percentual fechado de todos os pares cliente+categoria do usuário na
  /// safra [safraId] (ADR-029), com chave `<clienteId>_<categoriaId>` e cada
  /// par limitado a 100.
  Future<Map<String, double>> getClosedPercentTodos(
    String userId,
    String safraId,
  );
}
