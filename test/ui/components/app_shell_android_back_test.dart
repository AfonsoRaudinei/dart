import 'package:flutter_test/flutter_test.dart';
import 'package:soloforte_app/ui/components/app_shell.dart';

void main() {
  group('resolveAndroidShellBackStep', () {
    test('teclado aberto só fecha o teclado', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: true,
          modalOpen: true,
          mapSheetOpen: true,
          sideMenuOpen: true,
          isOnMap: false,
        ),
        AndroidShellBackStep.dismissKeyboard,
      );
    });

    test('modal ou sheet do mapa fecha antes do menu', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: true,
          mapSheetOpen: false,
          sideMenuOpen: true,
          isOnMap: true,
        ),
        AndroidShellBackStep.closeModal,
      );
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: true,
          sideMenuOpen: true,
          isOnMap: true,
        ),
        AndroidShellBackStep.closeModal,
      );
    });

    test('menu aberto fecha antes de voltar ao mapa', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: false,
          sideMenuOpen: true,
          isOnMap: false,
        ),
        AndroidShellBackStep.closeSideMenu,
      );
    });

    test('rota fora do mapa volta para /map', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: false,
          sideMenuOpen: false,
          isOnMap: false,
        ),
        AndroidShellBackStep.goToMap,
      );
    });

    test('mapa sem overlay pode sair do app', () {
      expect(
        resolveAndroidShellBackStep(
          keyboardOpen: false,
          modalOpen: false,
          mapSheetOpen: false,
          sideMenuOpen: false,
          isOnMap: true,
        ),
        AndroidShellBackStep.exitApp,
      );
    });
  });
}
