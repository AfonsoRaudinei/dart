import 'package:geolocator/geolocator.dart';

/// Configuração GNSS do SoloForte — perfis por uso (mapa vs GPS Walk vs leitura pontual).
/// Multi-constelação (GPS+GLONASS+BeiDou+Galileo) é delegada ao OS/chipset.

/// Stream padrão: ponto azul, geofence e mapa (sem `bestForNavigation` contínuo).
const LocationAccuracy soloforteGnssMapAccuracy = LocationAccuracy.best;
const int soloforteGnssMapDistanceFilter = 5;

const LocationSettings soloforteGnssMapLocationSettings = LocationSettings(
  accuracy: soloforteGnssMapAccuracy,
  distanceFilter: soloforteGnssMapDistanceFilter,
);

/// GPS Walk — coleta de vértices; único consumer de `bestForNavigation` contínuo.
const LocationAccuracy soloforteGnssWalkAccuracy =
    LocationAccuracy.bestForNavigation;
const int soloforteGnssWalkDistanceFilter = 2;

const LocationSettings soloforteGnssWalkLocationSettings = LocationSettings(
  accuracy: soloforteGnssWalkAccuracy,
  distanceFilter: soloforteGnssWalkDistanceFilter,
);

/// Leituras pontuais (check-in, centralizar mapa) — precisão de navegação sem stream.
const LocationSettings soloforteGnssPointReadLocationSettings =
    LocationSettings(
  accuracy: LocationAccuracy.bestForNavigation,
  distanceFilter: 0,
);

/// Alias legado — perfil do mapa.
const LocationSettings soloforteGnssLocationSettings =
    soloforteGnssMapLocationSettings;

/// Precisão máxima (metros) aceita para check-in de visita em campo.
const double soloforteGnssMaxCheckInAccuracyMeters = 30;

/// Precisão máxima (metros) aceita para atualizar o ponto azul ao vivo no mapa.
/// Leituras piores que isso só são aceitas se melhorarem a precisão do último
/// fix mostrado (evita que o marcador fique travado em sinal ruim prolongado).
const double soloforteGnssMaxLiveMarkerAccuracyMeters = 25;

/// Retorna true se a precisão GNSS é suficiente para check-in.
bool isGnssAccuracyAcceptableForCheckIn(double? accuracyMeters) {
  if (accuracyMeters == null) return false;
  return accuracyMeters <= soloforteGnssMaxCheckInAccuracyMeters;
}

/// Decide se [nextAccuracyM] deve substituir [lastAcceptedAccuracyM] no ponto azul.
/// `lastAcceptedAccuracyM == null` sempre aceita (primeiro fix).
bool shouldAcceptLiveLocationFix({
  required double? lastAcceptedAccuracyM,
  required double nextAccuracyM,
}) {
  if (lastAcceptedAccuracyM == null) return true;
  if (nextAccuracyM <= soloforteGnssMaxLiveMarkerAccuracyMeters) return true;
  return nextAccuracyM <= lastAcceptedAccuracyM;
}

/// Settings para requisições pontuais com timeout (ex.: geofence).
LocationSettings soloforteGnssLocationSettingsWithTimeout(Duration timeLimit) {
  return LocationSettings(
    accuracy: soloforteGnssPointReadLocationSettings.accuracy,
    distanceFilter: soloforteGnssMapDistanceFilter,
    timeLimit: timeLimit,
  );
}