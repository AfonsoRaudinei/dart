import 'package:flutter/material.dart';

/// Tela de bloqueio quando o SQLite local é mais novo que o app.
///
/// Sem botão de prosseguir, sem fallback e sem “Tentar de novo”:
/// o arquivo `soloforte.db` permanece intacto até reinstalar a versão nova.
class DatabaseSchemaDowngradeScreen extends StatelessWidget {
  const DatabaseSchemaDowngradeScreen({super.key});

  static const String message =
      'Este app foi atualizado. Reinstale a versão mais recente para continuar.';

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                message,
                style: TextStyle(
                  color: Color(0xFF333333),
                  fontSize: 15,
                  height: 1.6,
                  fontFamily: null,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
