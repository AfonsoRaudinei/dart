import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/html_templates/report_pptx_builder.dart';

/// 1×1 PNG válido para `_loadLogo` nos testes.
final _kTestLogoPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// Mock de assets para testes PPTX (logo + shell Humanizado opcional).
void registerPptxTestAssetBundle({bool includeShell = true}) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final key = utf8.decode(
          message!.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ),
        );
        if (includeShell &&
            (key.endsWith('soloforte_report_shell.pptx') ||
                key == kReportPptxShellAsset)) {
          final bytes = await File(kReportPptxShellAsset).readAsBytes();
          return ByteData.sublistView(bytes);
        }
        if (key == 'assets/images/soloforte_logo.png') {
          return ByteData.sublistView(_kTestLogoPng);
        }
        return null;
      });
}

void unregisterPptxTestAssetBundle() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', null);
}