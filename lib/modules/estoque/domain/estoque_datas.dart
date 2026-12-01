String estoqueDataIso(DateTime date) {
  final local = DateTime(date.year, date.month, date.day);
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

DateTime? estoqueDataParse(String? raw) {
  final value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  final data = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (data != null) {
    return DateTime(
      int.parse(data.group(1)!),
      int.parse(data.group(2)!),
      int.parse(data.group(3)!),
    );
  }
  return DateTime.tryParse(value)?.toLocal();
}

String estoqueDataExibicao(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}
