import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/modules/estoque/domain/estoque_catalogo.dart';

void main() {
  test('une sementes com categorias e unidades já criadas', () {
    final tipos = EstoqueCatalogo.unir(const [
      'adjuvante',
      'Fungicida',
      '  Semente  ',
    ], EstoqueCatalogo.sementesTipos);
    final unidades = EstoqueCatalogo.unir(const [
      'SC',
      'l',
      ' g ',
    ], EstoqueCatalogo.sementesUnidades);

    expect(tipos, [
      'Herbicida',
      'Fungicida',
      'Inseticida',
      'Fertilizante',
      'adjuvante',
      'Semente',
    ]);
    expect(unidades, ['L', 'kg', 'un', 'g', 'SC']);
    expect(EstoqueCatalogo.contem(tipos, ' ADJUVANTE '), isTrue);
    expect(EstoqueCatalogo.contem(unidades, 'sc'), isTrue);
    expect(EstoqueCatalogo.contem(tipos, ''), isFalse);
  });

  test('agrupa a sanfona pela categoria sem duplicar maiúsculas', () {
    final grupos = agruparEstoquePorTipo(const [
      ('Fungicida', 'fox'),
      ('Adjuvante', 'oleo'),
      ('fungicida', 'nitrofix'),
    ], (item) => item.$1);

    expect(grupos.map((grupo) => grupo.tipo), ['Fungicida', 'Adjuvante']);
    expect(grupos.first.itens.map((item) => item.$2), ['fox', 'nitrofix']);
  });
}
