import 'package:flutter/material.dart';
import 'package:soloforte_app/core/ui/sheets/solo_forte_sheet_visuals.dart';

import '../../../../ui/theme/premium/design_tokens.dart';
import 'novo_case_form_helpers.dart';

/// Campo "Data do Case", compartilhado entre criar e editar.
class NovoCaseDataPicker extends StatelessWidget {
  final DateTime? data;
  final ValueChanged<DateTime> onChanged;

  const NovoCaseDataPicker({
    super.key,
    required this.data,
    required this.onChanged,
  });

  Future<void> _selecionar(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: data ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) onChanged(picked);
  }

  static String _formatDatePtBr(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final selected = data;
    final v = SoloForteSheetVisuals.of(context);
    return GestureDetector(
      onTap: () => _selecionar(context),
      child: novoCaseFieldBox(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 18,
                color: context.themeAccent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  selected == null
                      ? 'Selecionar data'
                      : _formatDatePtBr(selected),
                  style: TextStyle(
                    color: selected == null ? v.subtitleColor : v.titleColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded, color: v.subtitleColor),
            ],
          ),
        ),
      ),
    );
  }
}
