import 'package:flutter/widgets.dart';

/// Estilo dos ícones de ocorrência, escolhido em Configurações › Mapa.
enum MapPinIconStyle {
  campo('Desenhos de campo'),
  siglas('Siglas'),
  atual('Atuais');

  const MapPinIconStyle(this.label);

  final String label;

  static MapPinIconStyle fromName(String? name) {
    for (final style in values) {
      if (style.name == name) return style;
    }
    return campo;
  }
}

/// Aparência dos pinos, entregue pela raiz do app.
///
/// Os pinos leem daqui para não dependerem de provider: sem este widget valem
/// os desenhos de campo, parados.
class MapPinAppearance extends InheritedWidget {
  const MapPinAppearance({
    super.key,
    required this.style,
    this.animate = false,
    required super.child,
  });

  final MapPinIconStyle style;

  /// Liga a flutuação dos pinos no mapa.
  final bool animate;

  static MapPinIconStyle styleOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapPinAppearance>()?.style ??
      MapPinIconStyle.campo;

  static bool animateOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MapPinAppearance>()?.animate ??
      false;

  @override
  bool updateShouldNotify(MapPinAppearance oldWidget) =>
      style != oldWidget.style || animate != oldWidget.animate;
}
