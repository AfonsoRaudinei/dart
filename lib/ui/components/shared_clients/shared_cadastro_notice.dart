import 'package:flutter/material.dart';

/// Aviso vermelho do cadastro que chegou de outro consultor. ADR-079.
class SharedCadastroNoticeBanner extends StatelessWidget {
  const SharedCadastroNoticeBanner({super.key, this.sharedByName});

  final String? sharedByName;

  static String messageFor(String? sharedByName) {
    final name = sharedByName?.trim() ?? '';
    if (name.isEmpty) return 'Dados compartilhados.';
    return 'Dados compartilhados por $name.';
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      messageFor(sharedByName),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Color(0xFFFF3B30),
      ),
    );
  }
}
