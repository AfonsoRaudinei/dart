import { Buffer } from "node:buffer";
import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import {
  createClient,
  type SupabaseClient,
} from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

/** Dia civil para chips NDVI (horário de Brasília). */
const NDVI_CIVIL_TZ = "America/Sao_Paulo";

function civilDateKeyBr(instant: Date): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: NDVI_CIVIL_TZ,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).format(instant);
}

function civilDateKeyFromIso8601(iso: string): string {
  return civilDateKeyBr(new Date(iso));
}

function addDaysToCivilDateKey(dateKey: string, deltaDays: number): string {
  const [y, m, d] = dateKey.split("-").map(Number);
  const utc = new Date(Date.UTC(y, m - 1, d));
  utc.setUTCDate(utc.getUTCDate() + deltaDays);
  return utc.toISOString().substring(0, 10);
}

type GeoJsonGeometry = {
  type: string;
  coordinates: unknown;
};

function isGeoJsonGeometry(value: unknown): value is GeoJsonGeometry {
  return (
    typeof value === "object" &&
    value !== null &&
    typeof (value as { type?: unknown }).type === "string" &&
    Array.isArray((value as { coordinates?: unknown }).coordinates)
  );
}

function bboxFromGeometry(geometry: GeoJsonGeometry): number[] | null {
  const values: number[] = [];
  const walk = (node: unknown) => {
    if (Array.isArray(node)) {
      if (
        node.length >= 2 &&
        typeof node[0] === "number" &&
        typeof node[1] === "number"
      ) {
        values.push(node[0], node[1]);
        return;
      }
      for (const child of node) walk(child);
    }
  };
  walk(geometry.coordinates);

  if (values.length < 2) return null;

  let minLon = Infinity;
  let minLat = Infinity;
  let maxLon = -Infinity;
  let maxLat = -Infinity;

  for (let i = 0; i < values.length; i += 2) {
    const lon = values[i];
    const lat = values[i + 1];
    if (lon < minLon) minLon = lon;
    if (lat < minLat) minLat = lat;
    if (lon > maxLon) maxLon = lon;
    if (lat > maxLat) maxLat = lat;
  }

  return [minLon, minLat, maxLon, maxLat];
}

/// Extensão geográfica da saída. Geometry, quando existe, só mascara.
function sentinelProcessBounds(
  bbox: number[],
  geometry?: GeoJsonGeometry,
) {
  const bounds: {
    bbox: number[];
    geometry?: GeoJsonGeometry;
    properties: { crs: string };
  } = {
    bbox,
    properties: {
      crs: "http://www.opengis.net/def/crs/EPSG/0/4326",
    },
  };
  if (geometry) bounds.geometry = geometry;
  return bounds;
}

/// Lado maior = maxSide. Proporção em graus, a mesma do LatLngBounds do card.
function outputSizeForBbox(
  bbox: number[],
  maxSide: number,
): { width: number; height: number } {
  const lonSpan = Math.max(bbox[2] - bbox[0], 1e-9);
  const latSpan = Math.max(bbox[3] - bbox[1], 1e-9);
  if (lonSpan >= latSpan) {
    return {
      width: maxSide,
      height: Math.max(1, Math.round(maxSide * (latSpan / lonSpan))),
    };
  }
  return {
    height: maxSide,
    width: Math.max(1, Math.round(maxSide * (lonSpan / latSpan))),
  };
}

/**
 * Classes SCL do Sentinel-2 L2A que não são lavoura: sombra de nuvem (3), nuvem
 * média (8) e alta (9) e cirrus (10). A 7 fica de fora: é "não classificado".
 */
const IS_CLOUD_SCRIPT = `
function isCloud(sample) {
  return [3, 8, 9, 10].includes(sample.SCL);
}
`;

// ── Evalscript amostra NDVI (UINT8) para estatísticas ───────────────────────
const SAMPLE_NO_DATA = 255;
const SAMPLE_CLOUD = 254;
const SAMPLE_NDVI_MAX = 253;
const NDVI_STATS_SAMPLE_EVALSCRIPT = `
//VERSION=3
function setup() {
  // Sem UINT8 o Sentinel Hub espera 0–1 e satura tudo em 255 (sem dado).
  return {
    input: ["B04", "B08", "SCL", "dataMask"],
    output: { bands: 1, sampleType: "UINT8" },
  };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (sample.dataMask === 0) return [${SAMPLE_NO_DATA}];
  if (isCloud(sample)) return [${SAMPLE_CLOUD}];
  const denom = sample.B08 + sample.B04;
  if (denom === 0) return [${SAMPLE_NO_DATA}];
  let ndvi = (sample.B08 - sample.B04) / denom;
  ndvi = Math.max(-0.2, Math.min(1, ndvi));
  return [Math.round(((ndvi + 0.2) / 1.2) * ${SAMPLE_NDVI_MAX})];
}
`;

type NdviStats = {
  ndviMin: number;
  ndviMax: number;
  ndviMean: number;
};

type FieldSample = {
  /** Nulo quando nenhum pixel do talhão tem NDVI válido. */
  stats: NdviStats | null;
  /** Parte do talhão sob nuvem ou sombra, de 0 a 100. */
  cloudPercent: number;
};

function decodeStatSample(
  encoded: number,
  spectralIndex: SpectralIndex,
): number {
  const t = encoded / SAMPLE_NDVI_MAX;
  if (spectralIndex === "ndre") return t * 0.65;
  if (spectralIndex === "ndmi") return t * 0.8 - 0.3;
  return t * 1.2 - 0.2;
}

function fieldSampleFromPixels(
  data: Uint8Array,
  spectralIndex: SpectralIndex = "ndvi",
): FieldSample | null {
  const values: number[] = [];
  let cloudy = 0;
  for (let i = 0; i < data.length; i += 4) {
    const encoded = data[i];
    if (encoded === SAMPLE_NO_DATA) continue;
    if (encoded === SAMPLE_CLOUD) {
      cloudy++;
      continue;
    }
    values.push(decodeStatSample(encoded, spectralIndex));
  }
  const total = values.length + cloudy;
  if (total === 0) return null;
  const sum = values.reduce((acc, value) => acc + value, 0);
  return {
    stats: values.length === 0 ? null : {
      ndviMin: Math.min(...values),
      ndviMax: Math.max(...values),
      ndviMean: sum / values.length,
    },
    cloudPercent: (cloudy / total) * 100,
  };
}

// ── Evalscript NDVI com colormap RdYlGn (Sentinel Hub) ──────────────────────
const NDVI_EVALSCRIPT = `
//VERSION=3
function setup() {
  return { input: ["B04", "B08", "SCL", "dataMask"], output: { bands: 4 } };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (isCloud(sample)) return [0, 0, 0, 0];
  let ndvi = (sample.B08 - sample.B04) / (sample.B08 + sample.B04);
  if (sample.B08 + sample.B04 === 0) return [0.2, 0.2, 0.2, sample.dataMask];
  if (ndvi < 0)   return [0.5, 0.0, 0.0, sample.dataMask];
  if (ndvi < 0.2) return [1.0, 0.3, 0.0, sample.dataMask];
  if (ndvi < 0.4) return [1.0, 0.8, 0.0, sample.dataMask];
  if (ndvi < 0.6) return [0.6, 0.9, 0.2, sample.dataMask];
  return [0.1, 0.6, 0.1, sample.dataMask];
}
`;

// ── Evalscript NDVI refinado (Ouro): faixa 0.2–0.4 amarelo-esverdeado ───────
const NDVI_REFINED_EVALSCRIPT = `
//VERSION=3
function setup() {
  return { input: ["B04", "B08", "SCL", "dataMask"], output: { bands: 4 } };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (isCloud(sample)) return [0, 0, 0, 0];
  let ndvi = (sample.B08 - sample.B04) / (sample.B08 + sample.B04);
  if (sample.B08 + sample.B04 === 0) return [0.2, 0.2, 0.2, sample.dataMask];
  if (ndvi < 0)   return [0.5, 0.0, 0.0, sample.dataMask];
  if (ndvi < 0.2) return [1.0, 0.3, 0.0, sample.dataMask];
  if (ndvi < 0.4) return [0.85, 0.92, 0.35, sample.dataMask];
  if (ndvi < 0.6) return [0.6, 0.9, 0.2, sample.dataMask];
  return [0.1, 0.6, 0.1, sample.dataMask];
}
`;

/**
 * NDRE dossel fechado: vermelho→verde (ruim→bom). Limiares 0 / 0,2 / 0,4 / 0,6
 * (faixa típica ~0,15–0,55; Barnes et al. 2000 — red edge / clorofila).
 */
const NDRE_EVALSCRIPT = `
//VERSION=3
function setup() {
  return { input: ["B04", "B05", "B08", "B11", "SCL", "dataMask"], output: { bands: 4 } };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (sample.dataMask === 0) return [0, 0, 0, 0];
  if (isCloud(sample)) return [0, 0, 0, 0];
  let idx = (sample.B08 - sample.B05) / (sample.B08 + sample.B05);
  if (sample.B08 + sample.B05 === 0) return [0.2, 0.2, 0.2, sample.dataMask];
  if (idx < 0)   return [0.5, 0.0, 0.0, sample.dataMask];
  if (idx < 0.2) return [1.0, 0.3, 0.0, sample.dataMask];
  if (idx < 0.4) return [1.0, 0.8, 0.0, sample.dataMask];
  if (idx < 0.6) return [0.6, 0.9, 0.2, sample.dataMask];
  return [0.1, 0.6, 0.1, sample.dataMask];
}
`;

/** NDMI (Gao 1996): marrom (seco) → azul-esverdeado (úmido). */
const NDMI_EVALSCRIPT = `
//VERSION=3
function setup() {
  return { input: ["B04", "B05", "B08", "B11", "SCL", "dataMask"], output: { bands: 4 } };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (sample.dataMask === 0) return [0, 0, 0, 0];
  if (isCloud(sample)) return [0, 0, 0, 0];
  let idx = (sample.B08 - sample.B11) / (sample.B08 + sample.B11);
  if (sample.B08 + sample.B11 === 0) return [0.2, 0.2, 0.2, sample.dataMask];
  if (idx < -0.15) return [107 / 255, 56 / 255, 26 / 255, sample.dataMask];
  if (idx < 0)     return [148 / 255, 86 / 255, 36 / 255, sample.dataMask];
  if (idx < 0.15)  return [199 / 255, 148 / 255, 72 / 255, sample.dataMask];
  if (idx < 0.30)  return [115 / 255, 184 / 255, 154 / 255, sample.dataMask];
  return [46 / 255, 133 / 255, 158 / 255, sample.dataMask];
}
`;

const NDRE_STATS_SAMPLE_EVALSCRIPT = `
//VERSION=3
function setup() {
  return {
    input: ["B04", "B05", "B08", "B11", "SCL", "dataMask"],
    output: { bands: 1, sampleType: "UINT8" },
  };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (sample.dataMask === 0) return [${SAMPLE_NO_DATA}];
  if (isCloud(sample)) return [${SAMPLE_CLOUD}];
  const denom = sample.B08 + sample.B05;
  if (denom === 0) return [${SAMPLE_NO_DATA}];
  let ndre = (sample.B08 - sample.B05) / denom;
  ndre = Math.max(0, Math.min(0.65, ndre));
  return [Math.round((ndre / 0.65) * ${SAMPLE_NDVI_MAX})];
}
`;

const NDMI_STATS_SAMPLE_EVALSCRIPT = `
//VERSION=3
function setup() {
  return {
    input: ["B04", "B05", "B08", "B11", "SCL", "dataMask"],
    output: { bands: 1, sampleType: "UINT8" },
  };
}
${IS_CLOUD_SCRIPT}
function evaluatePixel(sample) {
  if (sample.dataMask === 0) return [${SAMPLE_NO_DATA}];
  if (isCloud(sample)) return [${SAMPLE_CLOUD}];
  const denom = sample.B08 + sample.B11;
  if (denom === 0) return [${SAMPLE_NO_DATA}];
  let ndmi = (sample.B08 - sample.B11) / denom;
  ndmi = Math.max(-0.3, Math.min(0.5, ndmi));
  return [Math.round(((ndmi + 0.3) / 0.8) * ${SAMPLE_NDVI_MAX})];
}
`;

type SpectralIndex = "ndvi" | "ndre" | "ndmi";

function parseSpectralIndex(raw: unknown): SpectralIndex {
  if (raw === "ndre" || raw === "ndmi") return raw;
  return "ndvi";
}

function evalscriptForSpectralIndex(
  spectralIndex: SpectralIndex,
  refined: boolean,
): string {
  if (spectralIndex === "ndre") return NDRE_EVALSCRIPT;
  if (spectralIndex === "ndmi") return NDMI_EVALSCRIPT;
  return refined ? NDVI_REFINED_EVALSCRIPT : NDVI_EVALSCRIPT;
}

function statsEvalscriptForSpectralIndex(spectralIndex: SpectralIndex): string {
  if (spectralIndex === "ndre") return NDRE_STATS_SAMPLE_EVALSCRIPT;
  if (spectralIndex === "ndmi") return NDMI_STATS_SAMPLE_EVALSCRIPT;
  return NDVI_STATS_SAMPLE_EVALSCRIPT;
}

const COMMERCIAL_API_BASE = "https://services.sentinel-hub.com/api/v1";
const CDSE_API_BASE = "https://sh.dataspace.copernicus.eu/api/v1";

type SentinelBackendId = "commercial" | "cdse";

type SentinelBackendConfig = {
  id: SentinelBackendId;
  apiBase: string;
  tokenUrl: string;
  clientId: string;
  clientSecret: string;
  staticToken: string;
};

/** Revisita Sentinel-2 ~5 dias; órbitas vizinhas podem cruzar em 1–2 dias. */
const SENTINEL_REVISIT_WINDOW_DAYS = 5;

type SentinelSceneCandidate = { date: string; cloudCover: number };

function sentinelSceneCloudCover(properties: Record<string, unknown>): number {
  const value = properties["eo:cloud_cover"];
  return typeof value === "number" ? value : 100;
}

/** Janela fixa no calendário: cena nova não muda as datas das outras janelas. */
function revisitWindowOf(date: string): number {
  const day = Date.parse(`${date}T00:00:00Z`) / 86_400_000;
  return Math.floor(day / SENTINEL_REVISIT_WINDOW_DAYS);
}

/**
 * Lista do app: uma data por janela de revisita, a de menor `eo:cloud_cover`.
 * `cloudByDate` guarda todas as datas com cena, para atender pedido explícito.
 */
function thinSentinelDatesByRevisit(
  candidates: SentinelSceneCandidate[],
): { dates: string[]; cloudByDate: Record<string, number> } {
  const cloudByDate: Record<string, number> = {};
  for (const { date, cloudCover } of candidates) {
    cloudByDate[date] = Math.min(cloudByDate[date] ?? Infinity, cloudCover);
  }

  const newestFirst = (a: string, b: string) => b.localeCompare(a);
  const bestByWindow = new Map<number, string>();
  for (const date of Object.keys(cloudByDate).sort(newestFirst)) {
    const window = revisitWindowOf(date);
    const best = bestByWindow.get(window);
    if (best === undefined || cloudByDate[date] < cloudByDate[best]) {
      bestByWindow.set(window, date);
    }
  }
  return { dates: [...bestByWindow.values()].sort(newestFirst), cloudByDate };
}

// ── Sentinel Hub: buscar datas disponíveis ───────────────────────────────────
async function fetchSentinelDates(
  apiBase: string,
  bbox: number[],
  token: string,
  fromDate: string,
  toDate: string,
  cloudMax = 80,
): Promise<{
  dates: string[];
  catalogOk: boolean;
  /** false quando uma página falhou: faltar a data não prova que não há cena. */
  complete: boolean;
  cloudByDate: Record<string, number>;
}> {
  const searchUrl = `${apiBase}/catalog/1.0.0/search`;
  const candidates: SentinelSceneCandidate[] = [];
  let complete = true;
  let requestBody: Record<string, unknown> = {
    bbox: bbox,
    datetime: `${fromDate}T00:00:00Z/${toDate}T23:59:59Z`,
    collections: ["sentinel-2-l2a"],
    // CDSE recusa `sortby` (400 "problematic key"); a ordem vem de
    // thinSentinelDatesByRevisit depois de paginar o catálogo inteiro.
    limit: 50,
    filter: `eo:cloud_cover < ${cloudMax}`,
    "filter-lang": "cql2-text",
  };

  for (let page = 0; page < 30; page++) {
    const res = await fetch(searchUrl, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(requestBody),
    });

    if (!res.ok) {
      console.error("Sentinel catalog error:", await res.text());
      if (candidates.length > 0) {
        complete = false;
        break;
      }
      return { dates: [], catalogOk: false, complete: false, cloudByDate: {} };
    }

    const data = await res.json();
    for (const feature of data.features ?? []) {
      const props = feature.properties as Record<string, unknown> | undefined;
      const dt = props?.datetime as string | undefined;
      if (!dt) continue;
      candidates.push({
        date: civilDateKeyFromIso8601(dt),
        cloudCover: sentinelSceneCloudCover(props ?? {}),
      });
    }

    const links = data.links as Array<{
      rel: string;
      body?: Record<string, unknown>;
    }> | undefined;
    const nextLink = links?.find((link) => link.rel === "next");
    if (!nextLink?.body) break;
    requestBody = { ...requestBody, ...nextLink.body };
  }

  const thinned = thinSentinelDatesByRevisit(candidates);
  return {
    dates: thinned.dates,
    cloudByDate: thinned.cloudByDate,
    catalogOk: true,
    complete,
  };
}

async function decodePng(bytes: Uint8Array): Promise<Uint8Array> {
  const { PNG } = await import("npm:pngjs@7.0.0");
  // pngjs expects Node Buffer; Uint8Array alone breaks sync.read (readUInt32BE).
  return PNG.sync.read(Buffer.from(bytes)).data;
}

/** Sem cena que cubra o talhão, ou só com nuvem, o PNG sai todo transparente. */
async function isBlankPng(bytes: Uint8Array): Promise<boolean> {
  try {
    const rgba = await decodePng(bytes);
    for (let i = 3; i < rgba.length; i += 4) {
      if (rgba[i] > 0) return false;
    }
    return true;
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    console.error("Sentinel Hub image PNG parse error:", message);
    return false;
  }
}

// ── Sentinel Hub: buscar imagem NDVI em PNG base64 ──────────────────────────
async function fetchSentinelImage(
  apiBase: string,
  bbox: number[],
  token: string,
  date: string,
  geometry?: GeoJsonGeometry,
  cloudCoverageMax = 80,
  evalscript: string = NDVI_EVALSCRIPT,
): Promise<{ base64: string; blank: boolean } | { errorStatus: number }> {
  const bounds = sentinelProcessBounds(bbox, geometry);
  const size = outputSizeForBbox(bbox, 512);

  const body = {
    input: {
      bounds,
      data: [
        {
          type: "sentinel-2-l2a",
          dataFilter: {
            timeRange: {
              from: `${date}T00:00:00Z`,
              to: `${date}T23:59:59Z`,
            },
            maxCloudCoverage: cloudCoverageMax,
          },
        },
      ],
    },
    output: {
      width: size.width,
      height: size.height,
      responses: [
        {
          identifier: "default",
          format: { type: "image/png" },
        },
      ],
    },
    evalscript,
  };

  const res = await fetch(`${apiBase}/process`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  if (!res.ok) {
    console.error("Sentinel Hub process error:", await res.text());
    return { errorStatus: res.status };
  }

  const buffer = await res.arrayBuffer();
  const bytes = new Uint8Array(buffer);
  const binary = bytes.reduce((acc, byte) => acc + String.fromCharCode(byte), "");
  const base64 = btoa(binary);

  return { base64, blank: await isBlankPng(bytes) };
}

/** Amostra de 48 px: média do NDVI e nuvem só dentro do talhão. */
async function fetchSentinelNdviStats(
  apiBase: string,
  bbox: number[],
  token: string,
  date: string,
  geometry?: GeoJsonGeometry,
  cloudCoverageMax = 80,
  statsEvalscript: string = NDVI_STATS_SAMPLE_EVALSCRIPT,
  spectralIndex: SpectralIndex = "ndvi",
): Promise<FieldSample | null> {
  const bounds = sentinelProcessBounds(bbox, geometry);
  const size = outputSizeForBbox(bbox, 48);

  const body = {
    input: {
      bounds,
      data: [
        {
          type: "sentinel-2-l2a",
          dataFilter: {
            timeRange: {
              from: `${date}T00:00:00Z`,
              to: `${date}T23:59:59Z`,
            },
            maxCloudCoverage: cloudCoverageMax,
          },
        },
      ],
    },
    output: {
      width: size.width,
      height: size.height,
      responses: [
        {
          identifier: "default",
          format: { type: "image/png" },
        },
      ],
    },
    evalscript: statsEvalscript,
  };

  const res = await fetch(`${apiBase}/process`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  if (!res.ok) {
    console.error("Sentinel Hub stats error:", await res.text());
    return null;
  }

  try {
    const bytes = new Uint8Array(await res.arrayBuffer());
    return fieldSampleFromPixels(await decodePng(bytes), spectralIndex);
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    console.error("Sentinel Hub stats PNG parse error:", message);
    return null;
  }
}

// ── Planet: buscar datas disponíveis ────────────────────────────────────────
async function fetchPlanetDates(
  bbox: number[],
  apiKey: string,
  fromDate: string,
  toDate: string
): Promise<string[]> {
  const geometry = {
    type: "Polygon",
    coordinates: [[
      [bbox[0], bbox[1]],
      [bbox[2], bbox[1]],
      [bbox[2], bbox[3]],
      [bbox[0], bbox[3]],
      [bbox[0], bbox[1]],
    ]],
  };

  const body = {
    item_types: ["PSScene"],
    filter: {
      type: "AndFilter",
      config: [
        {
          type: "GeometryFilter",
          field_name: "geometry",
          config: geometry,
        },
        {
          type: "DateRangeFilter",
          field_name: "acquired",
          config: { gte: `${fromDate}T00:00:00Z`, lte: `${toDate}T23:59:59Z` },
        },
        {
          type: "RangeFilter",
          field_name: "cloud_cover",
          config: { lte: 0.8 },
        },
      ],
    },
  };

  const encoded = btoa(`${apiKey}:`);
  const res = await fetch("https://api.planet.com/data/v1/quick-search", {
    method: "POST",
    headers: {
      Authorization: `Basic ${encoded}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  if (!res.ok) return [];

  const data = await res.json();
  const dates: string[] = [];
  for (const feature of data.features ?? []) {
    const dt = feature.properties?.acquired as string | undefined;
    if (dt) dates.push(civilDateKeyFromIso8601(dt));
  }
  return [...new Set(dates)].sort((a, b) => b.localeCompare(a));
}

// ── Planet: buscar thumbnail de item específico ──────────────────────────────
async function fetchPlanetThumbnail(
  bbox: number[],
  apiKey: string,
  date: string
): Promise<string | null> {
  const geometry = {
    type: "Polygon",
    coordinates: [[
      [bbox[0], bbox[1]],
      [bbox[2], bbox[1]],
      [bbox[2], bbox[3]],
      [bbox[0], bbox[3]],
      [bbox[0], bbox[1]],
    ]],
  };

  const body = {
    item_types: ["PSScene"],
    filter: {
      type: "AndFilter",
      config: [
        { type: "GeometryFilter", field_name: "geometry", config: geometry },
        {
          type: "DateRangeFilter",
          field_name: "acquired",
          config: {
            gte: `${date}T00:00:00Z`,
            lte: `${date}T23:59:59Z`,
          },
        },
        { type: "RangeFilter", field_name: "cloud_cover", config: { lte: 0.8 } },
      ],
    },
  };

  const encoded = btoa(`${apiKey}:`);
  const searchRes = await fetch("https://api.planet.com/data/v1/quick-search", {
    method: "POST",
    headers: {
      Authorization: `Basic ${encoded}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });

  if (!searchRes.ok) return null;
  const searchData = await searchRes.json();
  const firstItem = searchData.features?.[0];
  if (!firstItem) return null;

  const thumbnailUrl =
    firstItem._links?.thumbnail ?? firstItem.links?.find((l: { rel: string; href: string }) => l.rel === "thumbnail")?.href;
  if (!thumbnailUrl) return null;

  const imgRes = await fetch(thumbnailUrl, {
    headers: { Authorization: `Basic ${encoded}` },
  });
  if (!imgRes.ok) return null;

  const buffer = await imgRes.arrayBuffer();
  const bytes = new Uint8Array(buffer);
  const binary = bytes.reduce((acc, byte) => acc + String.fromCharCode(byte), "");
  return btoa(binary);
}

type SentinelTokenCache = { token: string; expiresAtMs: number };
const sentinelTokenCaches = new Map<SentinelBackendId, SentinelTokenCache>();

function buildSentinelBackendConfigs(): SentinelBackendConfig[] {
  const preference = (Deno.env.get("NDVI_SENTINEL_PROVIDER") ?? "auto")
    .toLowerCase();

  const commercial: SentinelBackendConfig = {
    id: "commercial",
    apiBase: COMMERCIAL_API_BASE,
    tokenUrl:
      "https://services.sentinel-hub.com/auth/realms/main/protocol/openid-connect/token",
    clientId:
      Deno.env.get("SENTINEL_HUB_CLIENT_ID") ??
      Deno.env.get("SENTINEL_API_USER_ID") ??
      "",
    clientSecret: Deno.env.get("SENTINEL_HUB_CLIENT_SECRET") ?? "",
    staticToken:
      Deno.env.get("SENTINEL_HUB_TOKEN") ??
      Deno.env.get("SENTINEL_HUB_API_KEY") ??
      "",
  };
  if (!commercial.clientSecret) {
    commercial.clientSecret = Deno.env.get("SENTINEL_API_TOKEN") ?? "";
  }

  const cdse: SentinelBackendConfig = {
    id: "cdse",
    apiBase: CDSE_API_BASE,
    tokenUrl:
      "https://identity.dataspace.copernicus.eu/auth/realms/CDSE/protocol/openid-connect/token",
    clientId: Deno.env.get("CDSE_CLIENT_ID") ?? "",
    clientSecret: Deno.env.get("CDSE_CLIENT_SECRET") ?? "",
    staticToken: "",
  };

  const isConfigured = (cfg: SentinelBackendConfig) =>
    (cfg.clientId.trim() && cfg.clientSecret.trim()) || cfg.staticToken.trim();

  const ordered: SentinelBackendConfig[] = [];
  const pushIfConfigured = (cfg: SentinelBackendConfig) => {
    if (isConfigured(cfg)) ordered.push(cfg);
  };

  if (preference === "cdse") {
    pushIfConfigured(cdse);
    pushIfConfigured(commercial);
  } else if (preference === "commercial") {
    pushIfConfigured(commercial);
    pushIfConfigured(cdse);
  } else if (cdse.clientId && cdse.clientSecret) {
    pushIfConfigured(cdse);
    pushIfConfigured(commercial);
  } else {
    pushIfConfigured(commercial);
    pushIfConfigured(cdse);
  }

  return ordered;
}

async function resolveAccessTokenForBackend(
  cfg: SentinelBackendConfig,
): Promise<{ token: string | null; authError: string | null }> {
  const clientId = cfg.clientId.trim();
  const clientSecret = cfg.clientSecret.trim();
  const staticToken = cfg.staticToken.trim();

  if (clientId && clientSecret) {
    const now = Date.now();
    const cached = sentinelTokenCaches.get(cfg.id);
    if (cached && cached.expiresAtMs > now + 60_000) {
      return { token: cached.token, authError: null };
    }

    const res = await fetch(cfg.tokenUrl, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "client_credentials",
        client_id: clientId,
        client_secret: clientSecret,
      }),
    });

    if (!res.ok) {
      const detail = await res.text();
      console.error(`Sentinel OAuth error (${cfg.id}):`, detail);
      if (staticToken) {
        return {
          token: staticToken,
          authError: `${cfg.id}_oauth_failed_using_static`,
        };
      }
      return { token: null, authError: `${cfg.id}_oauth_failed` };
    }

    const data = await res.json();
    const accessToken = data.access_token as string | undefined;
    if (!accessToken) {
      return {
        token: staticToken || null,
        authError: `${cfg.id}_oauth_empty_token`,
      };
    }
    const expiresIn = (data.expires_in as number) ?? 3600;
    sentinelTokenCaches.set(cfg.id, {
      token: accessToken,
      expiresAtMs: now + expiresIn * 1000,
    });
    return { token: accessToken, authError: null };
  }

  if (staticToken) {
    return { token: staticToken, authError: null };
  }

  return { token: null, authError: `${cfg.id}_credentials_missing` };
}

type SentinelFetchAttempt = {
  imageBase64: string | null;
  availableDates: string[];
  finalDate: string;
  ndviMin: number;
  ndviMax: number;
  ndviMean: number;
  /** Nuvem dentro do talhão (%). Nulo quando a amostra falhou. */
  cloudCoverage: number | null;
  /** Imagem com as cores do Ouro. */
  refined: boolean;
  degradedReason: string | null;
  /** Pedido explícito de data ausente do catálogo — sem substituir por outra. */
  requestedDateNotAvailable?: boolean;
};

/** Nuvem da cena inteira (%) aceita no catálogo. */
const CATALOG_CLOUD_MAX = 80;
/** No Ouro, cena até este limite sai com as cores refinadas. */
const REFINED_SCENE_CLOUD_MAX = 30;
/** Com o talhão mais coberto que isto (%), a data não tem imagem útil. */
const FIELD_CLOUD_MAX = 80;
/** Quantas das datas mais novas são tentadas antes de ir para a mais limpa. */
const NEWEST_DATES_FIRST = 5;

/** Numa sequência nublada, depois das mais novas vai direto à cena mais limpa. */
function datesInFetchOrder(
  dates: string[],
  cloudByDate: Record<string, number>,
): string[] {
  const clearestFirst = dates.slice(NEWEST_DATES_FIRST)
    .sort((a, b) => cloudByDate[a] - cloudByDate[b]);
  return [...dates.slice(0, NEWEST_DATES_FIRST), ...clearestFirst];
}

async function userHasActiveOuroPlan(
  admin: SupabaseClient,
  userId: string,
): Promise<boolean> {
  const now = new Date().toISOString();
  const { data, error } = await admin
    .from("user_plans")
    .select("id")
    .eq("user_id", userId)
    .eq("ativo", true)
    .eq("plano", "ouro")
    .gt("expira_em", now)
    .limit(1);
  if (error) {
    console.error("user_plans ouro lookup error:", error.message);
    return false;
  }
  return (data?.length ?? 0) > 0;
}

async function trySentinelBackends(
  backends: SentinelBackendConfig[],
  bbox: number[],
  geometry: GeoJsonGeometry | undefined,
  fromDate: string,
  toDate: string,
  requestedDate: string | undefined,
  defaultDate: string,
  isOuro: boolean,
  spectralIndex: SpectralIndex,
): Promise<SentinelFetchAttempt> {
  let lastReason: string | null = backends.length === 0
    ? "sentinel_credentials_missing"
    : null;

  for (const backend of backends) {
    const { token, authError } = await resolveAccessTokenForBackend(backend);
    if (!token) {
      lastReason = authError;
      continue;
    }

    const catalog = await fetchSentinelDates(
      backend.apiBase,
      bbox,
      token,
      fromDate,
      toDate,
      CATALOG_CLOUD_MAX,
    );

    if (!catalog.catalogOk) {
      lastReason = `${backend.id}_catalog_failed`;
      continue;
    }
    if (catalog.dates.length === 0) {
      lastReason = `${backend.id}_no_scenes`;
      continue;
    }

    const requestedDateUnavailable = (date: string): SentinelFetchAttempt => ({
      imageBase64: null,
      availableDates: catalog.dates.filter((item) => item !== date),
      finalDate: date,
      ndviMin: 0,
      ndviMax: 0,
      ndviMean: 0,
      cloudCoverage: null,
      refined: false,
      degradedReason: `${backend.id}_requested_date_unavailable`,
      requestedDateNotAvailable: true,
    });

    if (requestedDate && catalog.cloudByDate[requestedDate] === undefined) {
      if (catalog.complete) return requestedDateUnavailable(requestedDate);
      lastReason = `${backend.id}_catalog_failed`;
      continue;
    }

    const datesToTry = requestedDate
      ? [requestedDate]
      : datesInFetchOrder(catalog.dates, catalog.cloudByDate);
    const blankDates = new Set<string>();
    let processFailed = false;

    for (const tryDate of datesToTry) {
      const refined = spectralIndex === "ndvi" && isOuro &&
        catalog.cloudByDate[tryDate] <= REFINED_SCENE_CLOUD_MAX;
      const evalscript = evalscriptForSpectralIndex(spectralIndex, refined);
      const statsEvalscript = statsEvalscriptForSpectralIndex(spectralIndex);
      let processGeometry: GeoJsonGeometry | undefined = geometry;
      let result = await fetchSentinelImage(
        backend.apiBase,
        bbox,
        token,
        tryDate,
        processGeometry,
        CATALOG_CLOUD_MAX,
        evalscript,
      );
      // Cota esgotada: insistir só gastaria mais.
      if ("errorStatus" in result && result.errorStatus === 429) {
        processFailed = true;
        break;
      }
      // Polígono recusado pelo process: repete só com bbox, sem máscara.
      if ("errorStatus" in result && geometry) {
        processGeometry = undefined;
        result = await fetchSentinelImage(
          backend.apiBase,
          bbox,
          token,
          tryDate,
          undefined,
          CATALOG_CLOUD_MAX,
          evalscript,
        );
      }
      if ("errorStatus" in result) {
        processFailed = true;
        continue;
      }
      if (result.blank) {
        blankDates.add(tryDate);
        continue;
      }

      const sample = await fetchSentinelNdviStats(
        backend.apiBase,
        bbox,
        token,
        tryDate,
        processGeometry,
        CATALOG_CLOUD_MAX,
        statsEvalscript,
        spectralIndex,
      );
      if (sample && sample.cloudPercent > FIELD_CLOUD_MAX) {
        blankDates.add(tryDate);
        continue;
      }

      return {
        imageBase64: result.base64,
        availableDates: catalog.dates.filter((date) => !blankDates.has(date)),
        finalDate: tryDate,
        ndviMin: sample?.stats?.ndviMin ?? 0,
        ndviMax: sample?.stats?.ndviMax ?? 0,
        ndviMean: sample?.stats?.ndviMean ?? 0,
        cloudCoverage: sample ? Math.round(sample.cloudPercent) : null,
        refined,
        degradedReason: null,
      };
    }

    if (requestedDate && blankDates.has(requestedDate)) {
      return requestedDateUnavailable(requestedDate);
    }
    lastReason = processFailed
      ? `${backend.id}_process_failed`
      : `${backend.id}_no_scenes`;
  }

  return {
    imageBase64: null,
    availableDates: [],
    finalDate: defaultDate,
    ndviMin: 0,
    ndviMax: 0,
    ndviMean: 0,
    cloudCoverage: null,
    refined: false,
    degradedReason: lastReason,
  };
}

// ── Handler principal ────────────────────────────────────────────────────────
serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Método não permitido." }), {
      status: 405,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  try {
    // ── 1. Parse e validação do body ────────────────────────────────────────
    let body: Record<string, unknown>;
    try {
      body = await req.json();
    } catch {
      return new Response(
        JSON.stringify({ error: "Body JSON inválido." }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const areaId = body.area_id as string | undefined;
    const geometry = isGeoJsonGeometry(body.geometry) ? body.geometry : undefined;
    const bodyBbox = body.bbox as number[] | undefined;
    const bbox = bodyBbox && bodyBbox.length === 4
      ? bodyBbox
      : geometry
        ? bboxFromGeometry(geometry)
        : null;
    const requestedDate = body.date as string | undefined;
    const source = (body.source as string | undefined) ?? "auto";
    const spectralIndex = parseSpectralIndex(body.spectral_index);

    if (!areaId || !bbox || bbox.length !== 4) {
      return new Response(
        JSON.stringify({ error: "area_id e bbox ou geometry são obrigatórios." }),
        {
          status: 400,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    // ── 2. Login: cada busca gasta cota do satélite ─────────────────────────
    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
      { auth: { persistSession: false } },
    );
    const jwt = (req.headers.get("Authorization") ?? "")
      .replace(/^Bearer\s+/i, "").trim();
    const { data: { user }, error: authError } = jwt
      ? await supabaseAdmin.auth.getUser(jwt)
      : { data: { user: null }, error: null };
    if (!user) {
      // Auth fora do ar não é usuário sem login.
      const authDown = authError?.status === 0 || authError?.status === 429 ||
        (authError?.status ?? 0) >= 500;
      return new Response(
        JSON.stringify(
          authDown
            ? { error: "auth_unavailable" }
            : { error: "unauthorized", message: "Faça login para ver o NDVI." },
        ),
        {
          status: authDown ? 503 : 401,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // ── 3. Leitura de secrets ───────────────────────────────────────────────
    const sentinelBackends = buildSentinelBackendConfigs();
    const planetApiKey = Deno.env.get("PLANET_API_KEY") ?? "";
    let sentinelDegradedReason: string | null = null;

    // ── 4. Janela de datas: últimos 90 dias (dia civil BR) ─────────────────
    const toDate = civilDateKeyBr(new Date());
    const fromDate = addDaysToCivilDateKey(toDate, -90);

    let imageBase64: string | null = null;
    let usedSource = "sentinel";
    let cloudCoverage: number | null = null;
    let availableDates: string[] = [];
    let finalDate = requestedDate ?? toDate;
    let ndviMin = 0;
    let ndviMax = 0;
    let ndviMean = 0;

    let requestedDateUnavailable = false;

    // ── 5. Sentinel Hub / CDSE (primária) ───────────────────────────────────
    if (source === "sentinel" || source === "auto") {
      const attempt = await trySentinelBackends(
        sentinelBackends,
        bbox,
        geometry,
        fromDate,
        toDate,
        requestedDate,
        finalDate,
        await userHasActiveOuroPlan(supabaseAdmin, user.id),
        spectralIndex,
      );
      requestedDateUnavailable = attempt.requestedDateNotAvailable ?? false;
      availableDates = attempt.availableDates;
      if (attempt.imageBase64) {
        imageBase64 = attempt.imageBase64;
        finalDate = attempt.finalDate;
        ndviMin = attempt.ndviMin;
        ndviMax = attempt.ndviMax;
        ndviMean = attempt.ndviMean;
        cloudCoverage = attempt.cloudCoverage;
        usedSource = attempt.refined ? "sentinel_refined" : "sentinel";
      } else {
        sentinelDegradedReason = attempt.degradedReason;
      }
    }

    // ── 6. Fallback: Planet (preview RGB — nao e NDVI) ─────────────────────
    if (
      !imageBase64 && spectralIndex === "ndvi" &&
      (source === "planet" || source === "auto") && planetApiKey
    ) {
      usedSource = "planet_preview";
      if (!sentinelDegradedReason && sentinelBackends.length === 0) {
        sentinelDegradedReason = "sentinel_credentials_missing";
      }
      const planetDates = await fetchPlanetDates(bbox, planetApiKey, fromDate, toDate);

      if (availableDates.length === 0) availableDates = planetDates;

      if (planetDates.length > 0) {
        if (requestedDate) {
          if (planetDates.includes(requestedDate)) {
            finalDate = requestedDate;
            imageBase64 = await fetchPlanetThumbnail(
              bbox,
              planetApiKey,
              finalDate,
            );
          } else if (source === "planet" || sentinelBackends.length === 0) {
            // Com Sentinel, quem decide é ele: a falha pode ser passageira.
            requestedDateUnavailable = true;
          }
        } else {
          finalDate = planetDates[0];
          imageBase64 = await fetchPlanetThumbnail(bbox, planetApiKey, finalDate);
        }
      }
    }

    if (!imageBase64 && requestedDate && requestedDateUnavailable) {
      return new Response(
        JSON.stringify({
          error: "requested_date_unavailable",
          message: `Nenhuma imagem para a data ${requestedDate}.`,
          date: requestedDate,
          available_dates: availableDates,
          sentinel_degraded_reason: sentinelDegradedReason,
        }),
        {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        },
      );
    }

    // ── 7. Resposta ─────────────────────────────────────────────────────────
    if (!imageBase64) {
      return new Response(
        JSON.stringify({
          error: "no_images_available",
          message: "Nenhuma imagem disponível para esta área e período.",
          sentinel_degraded_reason: sentinelDegradedReason,
        }),
        {
          status: 404,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        }
      );
    }

    const responseBody = {
      area_id: areaId,
      date: finalDate,
      source: usedSource,
      spectral_index: spectralIndex,
      is_ndvi: usedSource === "sentinel" || usedSource === "sentinel_refined",
      image_base64: imageBase64,
      available_dates: availableDates,
      cloud_coverage: cloudCoverage,
      ndvi_min: ndviMin,
      ndvi_max: ndviMax,
      ndvi_mean: ndviMean,
      sentinel_degraded_reason: usedSource === "planet_preview"
        ? sentinelDegradedReason
        : null,
    };

    return new Response(JSON.stringify(responseBody), {
      status: 200,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : "Erro interno.";
    console.error("ndvi-fetch error:", message);
    return new Response(
      JSON.stringify({ error: "internal_error", message }),
      {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      }
    );
  }
});
