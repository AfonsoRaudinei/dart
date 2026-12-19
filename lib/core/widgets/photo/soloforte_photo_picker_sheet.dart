import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../design/sf_icons.dart';
import '../../image/vegetal_filter.dart';
import '../../ui/sheets/soloforte_sheet.dart';
import '../../utils/app_logger.dart';

/// Origem da foto ao usar [resolveSoloFortePhotoPath] ou [showSoloFortePhotoPicker].
enum SoloFortePhotoPickerOrigin { camera, gallery, vegetal }

/// Ponto de entrada único do picker de foto compartilhado.
///
/// Fecha o sheet, resolve o arquivo (câmera, galeria ou inversão vegetal)
/// e chama [onPhotoSelected] com o path local. Cancelar o sheet não chama
/// o callback.
Future<void> showSoloFortePhotoPicker({
  required BuildContext context,
  required String label,
  required Future<void> Function(String path) onPhotoSelected,
  bool useRootNavigator = false,
}) async {
  final origin = await showSoloForteSheet<SoloFortePhotoPickerOrigin>(
    context: context,
    useRootNavigator: useRootNavigator,
    backgroundColor: null,
    showDragHandle: false,
    builder: (sheetContext) => SoloFortePhotoPickerSheet(label: label),
  );
  if (origin == null || !context.mounted) return;

  final path = await _resolvePhotoPath(origin);
  if (path == null || !context.mounted) return;

  await onPhotoSelected(path);
}

/// Captura ou seleciona foto conforme [origin], sem abrir o sheet de opções.
Future<String?> resolveSoloFortePhotoPath(SoloFortePhotoPickerOrigin origin) {
  return _resolvePhotoPath(origin);
}

/// Várias fotos da galeria numa sessão. Sem teto de quantidade: no iOS 14+
/// o PHPicker fica aberto e no Android abre o picker múltiplo. Cancelar ou
/// erro devolve lista vazia. Câmera e inversão vegetal continuam em
/// [resolveSoloFortePhotoPath].
Future<List<String>> resolveSoloForteGalleryPhotoPaths() async {
  try {
    final picked = await ImagePicker().pickMultiImage(
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    return picked.map((f) => f.path).toList();
  } catch (e, st) {
    AppLogger.error(
      'SoloFortePhotoPicker failed for gallery',
      error: e,
      stackTrace: st,
    );
    return const [];
  }
}

Future<String?> _resolvePhotoPath(SoloFortePhotoPickerOrigin origin) async {
  try {
    switch (origin) {
      case SoloFortePhotoPickerOrigin.camera:
        return await _pickRaw(ImageSource.camera);
      case SoloFortePhotoPickerOrigin.gallery:
        return await _pickRaw(ImageSource.gallery);
      case SoloFortePhotoPickerOrigin.vegetal:
        return await _pickVegetalInversion();
    }
  } catch (e, st) {
    AppLogger.error(
      'SoloFortePhotoPicker failed for $origin',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}

Future<String?> _pickRaw(ImageSource source) async {
  final picked = await ImagePicker().pickImage(
    source: source,
    maxWidth: 1200,
    maxHeight: 1200,
    imageQuality: 85,
  );
  return picked?.path;
}

Future<String?> _pickVegetalInversion() async {
  final picked = await ImagePicker().pickImage(
    source: ImageSource.camera,
    maxWidth: 1200,
    maxHeight: 1200,
    imageQuality: 85,
  );
  if (picked == null) return null;

  final sourceBytes = await File(picked.path).readAsBytes();
  final filtered = await compute(encodeVegetalFilteredJpeg, sourceBytes);
  if (filtered == null) {
    AppLogger.warning(
      'Inversão vegetal: decode/encode retornou null',
      tag: 'PhotoPicker',
    );
    return null;
  }

  final dir = await getTemporaryDirectory();
  final out = File(
    '${dir.path}/vegetal_${DateTime.now().millisecondsSinceEpoch}.jpg',
  );
  await out.writeAsBytes(filtered, flush: true);
  return out.path;
}

/// Bottom sheet com as três origens de foto. Não instanciar direto —
/// usar [showSoloFortePhotoPicker].
class SoloFortePhotoPickerSheet extends StatelessWidget {
  final String label;

  const SoloFortePhotoPickerSheet({
    super.key,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final v = SoloForteSheetVisuals.of(context);
    final isIos = v.isIos;
    final cardBg = isIos
        ? v.cardBackground
        : Theme.of(context).scaffoldBackgroundColor;
    final titleColor = v.isIos ? v.titleColor : null;
    final subColor = isIos ? v.subtitleColor : null;
    final radius = v.sheetRadius;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(radius),
        border: isIos
            ? Border.all(color: v.cardBorder)
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: v.handleSize.width,
            height: v.handleSize.height,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: isIos
                  ? v.handleColor
                  : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 16, right: 16),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: titleColor,
              ),
            ),
          ),
          _PhotoPickerTile(
            icon: Icons.camera_alt,
            iconBg: isIos
                ? v.iconBackground
                : Colors.blue.shade50,
            iconFg: isIos
                ? v.iconStroke
                : Colors.blue.shade600,
            title: 'Câmera',
            subtitle: 'Tirar nova foto',
            titleColor: titleColor,
            subtitleColor: subColor,
            onTap: () =>
                Navigator.of(context).pop(SoloFortePhotoPickerOrigin.camera),
          ),
          _PhotoPickerTile(
            icon: Icons.photo_library,
            iconBg: isIos
                ? v.iconBackground
                : Colors.purple.shade50,
            iconFg: isIos
                ? v.iconStroke
                : Colors.purple.shade600,
            title: 'Galeria',
            subtitle: 'Escolher da biblioteca de fotos',
            titleColor: titleColor,
            subtitleColor: subColor,
            onTap: () =>
                Navigator.of(context).pop(SoloFortePhotoPickerOrigin.gallery),
          ),
          _PhotoPickerTile(
            icon: SFIcons.leaf,
            iconBg: isIos
                ? v.iconBackground
                : Colors.green.shade50,
            iconFg: isIos
                ? v.iconStroke
                : Colors.green.shade700,
            title: 'Inversão vegetal',
            subtitle: 'O verde fica branco e o resto, preto',
            titleColor: titleColor,
            subtitleColor: subColor,
            onTap: () =>
                Navigator.of(context).pop(SoloFortePhotoPickerOrigin.vegetal),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _PhotoPickerTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final String title;
  final String subtitle;
  final Color? titleColor;
  final Color? subtitleColor;
  final VoidCallback onTap;

  const _PhotoPickerTile({
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.title,
    required this.subtitle,
    required this.titleColor,
    required this.subtitleColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Material transparente: o card do sheet pinta o fundo num BoxDecoration,
    // e sem ele o ripple do ListTile fica atrás dessa cor.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: iconBg,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconFg),
        ),
        title: Text(title, style: TextStyle(color: titleColor)),
        subtitle: Text(subtitle, style: TextStyle(color: subtitleColor)),
        onTap: onTap,
      ),
    );
  }
}
