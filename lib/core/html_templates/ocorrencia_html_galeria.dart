import 'relatorio_html_renderer.dart';

/// Galeria por categoria do relatório de ocorrência.
///
/// A capa ([heroPath]) já abre o registro fotográfico como Foto 1. Ela conta
/// no total da categoria, mas não entra de novo na grade. Com
/// [categoryInLabel] falso o rótulo traz só a contagem ("4 fotos").
abstract final class OcorrenciaHtmlGaleria {
  static Future<String> render(
    List<({String categoriaLabel, List<String> fotos})> grupos, {
    required int firstNumber,
    Map<String, String> captions = const {},
    String? heroPath,
    bool categoryInLabel = true,
  }) async {
    final hero = heroPath?.trim() ?? '';
    var heroSkipped = false;
    final sb = StringBuffer();
    var fotoIndex = 0;
    for (final grupo in grupos) {
      final imagens = <({String path, String src})>[];
      var total = 0;
      for (final path in grupo.fotos) {
        if (!heroSkipped && hero.isNotEmpty && path == hero) {
          heroSkipped = true;
          total++;
          continue;
        }
        final base64 = await RelatorioHtmlRenderer.photoPathToBase64(path);
        if (base64 != null && base64.isNotEmpty) {
          imagens.add((path: path, src: base64));
          total++;
        }
      }
      if (imagens.isEmpty) continue;

      final countLabel = total == 1 ? '1 foto' : '$total fotos';
      final label = categoryInLabel
          ? '${RelatorioHtmlRenderer.escapeHtml(grupo.categoriaLabel)} · '
                '$countLabel'
          : countLabel;
      sb.write('<p class="sf-group-label">$label</p>');
      sb.write('<div class="sf-figure-grid">');
      for (final image in imagens) {
        fotoIndex++;
        final numero = firstNumber + fotoIndex - 1;
        final userCaption = captions[image.path]?.trim();
        final label = (userCaption != null && userCaption.isNotEmpty)
            ? RelatorioHtmlRenderer.escapeHtml(userCaption)
            : 'Foto $numero';
        sb.write('''
          <figure class="sf-figure">
            <input type="checkbox" id="sf-foto-$fotoIndex" class="sf-lb-toggle" hidden>
            <label for="sf-foto-$fotoIndex" class="galeria-foto">
              <img data-sf-photo src="${image.src}" alt="$label" loading="lazy">
            </label>
            <figcaption>$label</figcaption>
          </figure>
        ''');
      }
      sb.write('</div>');
    }
    return sb.toString();
  }
}
