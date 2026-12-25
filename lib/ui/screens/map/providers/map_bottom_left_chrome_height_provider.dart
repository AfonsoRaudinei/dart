import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Altura medida do chrome inferior esquerdo (cards + toolbar ou spacer).
///
/// A faixa NDVI usa isso para sentar acima do chrome real.
final mapBottomLeftChromeHeightProvider = StateProvider<double>((ref) => 0);

/// Mede [child] e publica a altura em [mapBottomLeftChromeHeightProvider].
class MapBottomLeftChromeHeightReporter extends ConsumerStatefulWidget {
  const MapBottomLeftChromeHeightReporter({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MapBottomLeftChromeHeightReporter> createState() =>
      _MapBottomLeftChromeHeightReporterState();
}

class _MapBottomLeftChromeHeightReporterState
    extends ConsumerState<MapBottomLeftChromeHeightReporter> {
  final GlobalKey _key = GlobalKey();

  void _publish() {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final height = box.size.height;
    final current = ref.read(mapBottomLeftChromeHeightProvider);
    if ((current - height).abs() < 0.5) return;
    ref.read(mapBottomLeftChromeHeightProvider.notifier).state = height;
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _publish();
    });
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _publish();
        });
        return true;
      },
      child: SizeChangedLayoutNotifier(
        child: KeyedSubtree(key: _key, child: widget.child),
      ),
    );
  }
}
