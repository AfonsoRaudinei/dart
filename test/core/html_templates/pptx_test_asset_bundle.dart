import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/core/html_templates/report_pptx_builder.dart';

/// Mock de assets para testes PPTX (logo + shell Humanizado).
void registerPptxTestAssetBundle() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
        final key = utf8.decode(message!.buffer.asUint8List());
        if (key.endsWith('soloforte_report_shell.pptx') ||
            key == kReportPptxShellAsset) {
          return const StandardMessageCodec().encodeMessage(
            await File(kReportPptxShellAsset).readAsBytes(),
          );
        }
        if (key == 'assets/images/soloforte_logo.png') {
          return const StandardMessageCodec().encodeMessage(
            Uint8List.fromList([
              0x89,
              0x50,
              0x4E,
              0x47,
              0x0D,
              0x0A,
              0x1A,
              0x0A,
            ]),
          );
        }
        return null;
      });
}

void unregisterPptxTestAssetBundle() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', null);
}