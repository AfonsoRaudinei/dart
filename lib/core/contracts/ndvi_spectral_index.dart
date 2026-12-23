/// Índice espectral pedido na toolbar do mapa e na Edge `ndvi-fetch`.
enum NdviSpectralIndex {
  ndvi('ndvi'),
  ndre('ndre'),
  ndmi('ndmi');

  const NdviSpectralIndex(this.wire);

  final String wire;

  static NdviSpectralIndex fromWire(String? value) {
    switch (value) {
      case 'ndre':
        return NdviSpectralIndex.ndre;
      case 'ndmi':
        return NdviSpectralIndex.ndmi;
      default:
        return NdviSpectralIndex.ndvi;
    }
  }
}