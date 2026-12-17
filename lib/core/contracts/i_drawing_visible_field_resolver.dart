/// Resolve ids de talhão do desenho que saíram do mapa para o polígono ativo.
abstract class IDrawingVisibleFieldResolver {
  Future<String?> resolveVisibleFieldId(String fieldId);
}