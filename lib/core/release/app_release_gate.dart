import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../router/app_router.dart';
import '../ui/sheets/solo_forte_sheet_visuals.dart';
import '../ui/sheets/soloforte_sheet.dart';
import '../utils/app_logger.dart';
import 'app_release_policy.dart';
import 'app_release_policy_store.dart';

/// Aviso leve ou bloqueio obrigatório por cima de qualquer rota.
///
/// O [BuildContext] do `builder` do [MaterialApp] fica acima do [Navigator].
/// O sheet usa o context do navigator do GoRouter, no pós-frame.
class AppReleaseGate extends ConsumerStatefulWidget {
  const AppReleaseGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppReleaseGate> createState() => _AppReleaseGateState();
}

class _AppReleaseGateState extends ConsumerState<AppReleaseGate>
    with WidgetsBindingObserver {
  AppReleaseLevel _level = AppReleaseLevel.none;
  String? _storeUrl;
  String? _latest;
  String? _sessionDismissedLatest;
  bool _checking = false;
  bool _checkAgain = false;
  bool _sheetOpen = false;
  bool _softScheduled = false;
  bool _closedByButton = false;
  int _softContextAttempts = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final cached = ref.read(appReleasePolicyStoreProvider).peekOfflineHard();
    if (cached.level == AppReleaseLevel.hard) {
      _level = AppReleaseLevel.hard;
      _storeUrl = cached.storeUrl;
      _latest = cached.latestVersion;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh() async {
    if (_checking) {
      _checkAgain = true;
      return;
    }
    _checking = true;
    final store = ref.read(appReleasePolicyStoreProvider);
    try {
      final cachedHard = store.peekOfflineHard();
      if (cachedHard.level == AppReleaseLevel.hard && mounted) {
        _apply(cachedHard);
      }
      final result = await store.load();
      if (!mounted) return;
      _apply(result);
      if (_level == AppReleaseLevel.soft) {
        _scheduleSoft(result);
      }
    } catch (error) {
      AppLogger.warning(
        'Falha ao consultar a política de versão',
        tag: 'AppRelease',
        error: error,
      );
    } finally {
      _checking = false;
      if (_checkAgain && mounted) {
        _checkAgain = false;
        unawaited(_refresh());
      }
    }
  }

  void _apply(AppReleaseView view) {
    var level = view.level;
    if (level == AppReleaseLevel.soft &&
        view.latestVersion != null &&
        view.latestVersion == _sessionDismissedLatest) {
      level = AppReleaseLevel.none;
    }
    setState(() {
      _level = level;
      _storeUrl = view.storeUrl;
      _latest = view.latestVersion;
    });
  }

  void _scheduleSoft(AppReleaseView view) {
    final latest = view.latestVersion;
    if (latest == null || latest.isEmpty) return;
    if (_level != AppReleaseLevel.soft) return;
    if (_sheetOpen || _softScheduled) return;
    if (latest == _sessionDismissedLatest) return;
    _softContextAttempts = 0;
    _softScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _softScheduled = false;
      if (!mounted || _sheetOpen || _level != AppReleaseLevel.soft) return;
      if (_latest != latest) return;
      unawaited(_showSoft(latest, view.storeUrl));
    });
  }

  Future<void> _showSoft(String latest, String? storeUrl) async {
    if (_sheetOpen || _level != AppReleaseLevel.soft) return;
    final navContext = ref
        .read(routerProvider)
        .routerDelegate
        .navigatorKey
        .currentContext;
    if (navContext == null || !navContext.mounted) {
      _retrySoftWhenNavigatorReady(latest, storeUrl);
      return;
    }
    _softContextAttempts = 0;
    _sheetOpen = true;
    _closedByButton = false;
    try {
      await showSoloForteSheet<void>(
        context: navContext,
        isDismissible: true,
        enableDrag: true,
        builder: (sheetContext) {
          return _SoftReleaseSheet(
            onUpdate: () {
              unawaited(
                _closeSoft(
                  sheetContext,
                  latest,
                  storeUrl: storeUrl,
                  openStore: true,
                ),
              );
            },
            onLater: () {
              unawaited(
                _closeSoft(
                  sheetContext,
                  latest,
                  storeUrl: null,
                  openStore: false,
                ),
              );
            },
          );
        },
      );
      if (!_closedByButton && mounted) {
        await _persistDismiss(latest);
      }
    } catch (error) {
      AppLogger.warning(
        'Não foi possível mostrar o aviso de versão',
        tag: 'AppRelease',
        error: error,
      );
    } finally {
      _sheetOpen = false;
    }
  }

  /// O navigator do GoRouter pode ainda não ter context. Reagenda o aviso
  /// leve no próximo frame, no máximo 8 vezes. Não grava dispensa.
  void _retrySoftWhenNavigatorReady(String latest, String? storeUrl) {
    if (_softContextAttempts >= 8) return;
    if (_softScheduled) return;
    _softContextAttempts++;
    _softScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _softScheduled = false;
      if (!mounted || _sheetOpen || _level != AppReleaseLevel.soft) return;
      if (_latest != latest) return;
      unawaited(_showSoft(latest, storeUrl));
    });
  }

  Future<void> _closeSoft(
    BuildContext sheetContext,
    String latest, {
    required String? storeUrl,
    required bool openStore,
  }) async {
    _closedByButton = true;
    await _persistDismiss(latest);
    if (sheetContext.mounted) {
      Navigator.of(sheetContext).pop();
    }
    if (openStore) {
      await _openStore(storeUrl);
    }
  }

  Future<void> _persistDismiss(String latest) {
    _sessionDismissedLatest = latest;
    final store = ref.read(appReleasePolicyStoreProvider);
    return store.dismissLatest(latest);
  }

  Future<void> _openStore(String? url) async {
    final uri = _storeUri(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (error) {
      AppLogger.warning(
        'Não foi possível abrir a loja',
        tag: 'AppRelease',
        error: error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_level == AppReleaseLevel.hard) {
      return _HardReleaseScreen(
        onUpdate: () => unawaited(_openStore(_storeUrl)),
      );
    }
    return widget.child;
  }
}

Uri? _storeUri(String? url) {
  if (url == null || url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  return uri;
}

class _HardReleaseScreen extends StatelessWidget {
  const _HardReleaseScreen({required this.onUpdate});

  final VoidCallback onUpdate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = theme.textTheme.bodyLarge;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Esta versão do SoloForte precisa ser atualizada para continuar.',
                textAlign: TextAlign.center,
                style:
                    body?.copyWith(color: scheme.onSurface) ??
                    TextStyle(color: scheme.onSurface),
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: onUpdate, child: const Text('Atualizar')),
            ],
          ),
        ),
      ),
    );
  }
}

class _SoftReleaseSheet extends StatelessWidget {
  const _SoftReleaseSheet({required this.onUpdate, required this.onLater});

  final VoidCallback onUpdate;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final visual = SoloForteSheetVisuals.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Há uma versão nova do SoloForte.',
            style: TextStyle(
              color: visual.titleColor,
              fontSize: visual.titleFontSize,
              fontWeight: visual.titleWeight,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: visual.ctaBackground,
              foregroundColor: visual.ctaText,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(visual.ctaRadius),
              ),
            ),
            onPressed: onUpdate,
            child: const Text('Atualizar'),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: visual.ghostText),
            onPressed: onLater,
            child: const Text('Agora não'),
          ),
        ],
      ),
    );
  }
}
