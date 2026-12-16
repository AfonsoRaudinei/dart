import 'dart:typed_data';

class ReportPptxPackImage {
  const ReportPptxPackImage({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

class ReportPptxPackParagraph {
  const ReportPptxPackParagraph.plain(this.text)
    : label = '',
      value = '',
      isRow = false;

  const ReportPptxPackParagraph.row({required this.label, required this.value})
    : text = '',
      isRow = true;

  final String text;
  final String label;
  final String value;
  final bool isRow;
}

class ReportPptxPackSlide {
  const ReportPptxPackSlide({
    required this.title,
    this.kicker = '',
    this.paragraphs = const [],
    this.image,
    this.image2,
    this.imageExt,
  });

  final String title;
  final String kicker;
  final List<ReportPptxPackParagraph> paragraphs;
  final ReportPptxPackImage? image;
  final ReportPptxPackImage? image2;
  final String? imageExt;
}

class PackMediaEntry {
  const PackMediaEntry({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

class PackEmuBox {
  const PackEmuBox(this.cx, this.cy);

  final int cx;
  final int cy;
}