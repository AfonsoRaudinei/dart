import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Onde a imagem NDVI do cache está agora.
///
/// O cache guarda o caminho completo, e o iOS troca a pasta do app numa
/// atualização: o arquivo vai junto, o endereço antigo não vale mais.
/// Devolve o próprio caminho se ele existe, o mesmo arquivo em
/// `Documents/ndvi` se mudou de pasta, ou nulo se sumiu, para o repositório
/// buscar de novo.
Future<String?> resolveNdviImagePath(String? storedPath) async {
  final stored = storedPath?.trim() ?? '';
  if (stored.isEmpty) return null;
  if (await File(stored).exists()) return stored;
  try {
    final documents = await getApplicationDocumentsDirectory();
    final current = p.join(documents.path, 'ndvi', p.basename(stored));
    return await File(current).exists() ? current : null;
  } catch (_) {
    // Sem a pasta do app não dá para concluir que o arquivo sumiu.
    return stored;
  }
}
