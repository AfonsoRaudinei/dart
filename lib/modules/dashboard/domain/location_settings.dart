import 'package:geolocator/geolocator.dart';
import 'package:soloforte_app/modules/dashboard/domain/user_location_fix.dart';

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

/// Idade máxima da última posição em cache aceita para check-in (sem fix ao vivo).
const Duration soloforteGnssMaxLastKnownAgeForCheckIn = Duration(minutes: 5);

/// Fallback de centralizar mapa / leituras gerais — mais permissivo que check-in.
const Duration soloforteGnssMaxLastKnownAgeGeneral = Duration(minutes: 30);

/// Precisão máxima (metros) da última posição aceita para centralizar o mapa.
const double soloforteGnssMaxLastKnownAccuracyGeneralMeters = 100;

/// Precisão máxima (metros) aceita para atualizar o ponto azul ao vivo no mapa.
/// Leituras piores que isso só são aceitas se melhorarem a precisão do último
/// fix mostrado (evita que o marcador fique travado em sinal ruim prolongado).
const double soloforteGnssMaxLiveMarkerAccuracyMeters = 25;

/// GPS Walk — precisão máxima para aceitar um vértice (mesmo teto do ponto azul).
const double soloforteGnssMaxWalkVertexAccuracyMeters = 25;

/// Distância mínima entre vértices consecutivos ao caminhar o perímetro.
const double soloforteGnssMinWalkSegmentMeters = 3;

/// GPS Walk — precisão para contar um fix como “GPS firmou” no warm-up.
const double soloforteGnssWalkWarmupAccuracyMeters = 12;

/// GPS Walk — fixes consecutivos ≤ [soloforteGnssWalkWarmupAccuracyMeters] para liberar vértices.
const int soloforteGnssWalkWarmupGoodFixes = 3;

/// GPS Walk — após este tempo, libera se o último fix ainda cabe no teto de 25 m.
const Duration soloforteGnssWalkWarmupTimeout = Duration(seconds: 8);

/// GPS Walk — velocidade máxima (m/s) entre fixes aceitos; acima disso é salto.
const double soloforteGnssWalkMaxSpeedMps = 4.0;

/// GPS Walk — janela da média móvel de lat/lng após o warm-up.
const int soloforteGnssWalkSmoothWindow = 3;

/// Abaixo disso o overlay de caminhada marca sinal excelente.
const double soloforteGnssWalkExcellentAccuracyMeters = 8;

/// Retorna true se a precisão GNSS é suficiente para check-in.
bool isGnssAccuracyAcceptableForCheckIn(double? accuracyMeters) {
  if (accuracyMeters == null) return false;
  return accuracyMeters <= soloforteGnssMaxCheckInAccuracyMeters;
}

/// Pré-check do stream antes de abrir o sheet de check-in (mesma regra de precisão).
bool isStreamFixAcceptableForCheckInPreview(UserLocationFix? fix) {
  if (fix == null) return false;
  return isGnssAccuracyAcceptableForCheckIn(fix.accuracyM);
}

/// Última posição do SO só vale para check-in se for recente e precisa.
bool isLastKnownPositionAcceptableForCheckIn({
  required DateTime timestamp,
  required double accuracyMeters,
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  if (reference.difference(timestamp) >
      soloforteGnssMaxLastKnownAgeForCheckIn) {
    return false;
  }
  return isGnssAccuracyAcceptableForCheckIn(accuracyMeters);
}

/// Última posição aceita para fallback geral (ex.: centralizar mapa).
bool isLastKnownPositionAcceptable({
  required DateTime timestamp,
  required double accuracyMeters,
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  if (reference.difference(timestamp) > soloforteGnssMaxLastKnownAgeGeneral) {
    return false;
  }
  if (accuracyMeters <= 0) return false;
  return accuracyMeters <= soloforteGnssMaxLastKnownAccuracyGeneralMeters;
}

/// Rejeita simulador / mock location para check-in de visita.
bool isTrustworthyPositionForCheckIn(Position position) {
  if (position.isMocked) return false;
  return isGnssAccuracyAcceptableForCheckIn(position.accuracy);
}

/// Precisão suficiente para gravar vértice no GPS Walk.
bool isGnssAccuracyAcceptableForGpsWalkVertex(double? accuracyMeters) {
  if (accuracyMeters == null || accuracyMeters <= 0) return false;
  return accuracyMeters <= soloforteGnssMaxWalkVertexAccuracyMeters;
}

/// Rejeita mock e precisão ruim para vértice do GPS Walk (stream ou ponto manual).
bool isTrustworthyPositionForGpsWalk(Position position) {
  if (position.isMocked) return false;
  return isGnssAccuracyAcceptableForGpsWalkVertex(position.accuracy);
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
    distanceFilter: soloforteGnssPointReadLocationSettings.distanceFilter,
    timeLimit: timeLimit,
  );
}
