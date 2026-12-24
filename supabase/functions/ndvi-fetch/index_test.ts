// Executa o handler real do index.ts. Só a rede é trocada por dublês.
// deno test --allow-env --allow-read --import-map=supabase/functions/ndvi-fetch/testing/import_map.json supabase/functions/ndvi-fetch/
import { Buffer } from "node:buffer";
import {
  assert,
  assertAlmostEquals,
  assertEquals,
} from "https://deno.land/std@0.168.0/testing/asserts.ts";
import { PNG } from "npm:pngjs@7.0.0";
import { ndviHandler } from "./testing/serve_stub.ts";
import { auth, plan } from "./testing/supabase_stub.ts";

Deno.env.set("NDVI_SENTINEL_PROVIDER", "cdse");
Deno.env.set("CDSE_CLIENT_ID", "id");
Deno.env.set("CDSE_CLIENT_SECRET", "secret");
for (
  const name of [
    "SENTINEL_HUB_CLIENT_ID",
    "SENTINEL_API_USER_ID",
    "SENTINEL_HUB_CLIENT_SECRET",
    "SENTINEL_HUB_TOKEN",
    "SENTINEL_HUB_API_KEY",
    "SENTINEL_API_TOKEN",
    "PLANET_API_KEY",
  ]
) Deno.env.delete(name);

await import("./index.ts");

type Scene = {
  date: string;
  cloud: number;
  noData?: boolean;
  /** Pixels só desta cena; sem eles vale `sky.pixels`. */
  pixels?: Pixel[];
};
type ProcessCall = { date: string; stats: boolean; cloudMax: number };
/** SCL 4 é vegetação; sem informar, o pixel é limpo. */
type Pixel = {
  B04: number;
  B08: number;
  B05?: number;
  B11?: number;
  SCL?: number;
};

const sky = {
  scenes: [] as Scene[],
  /** Pixels do talhão; B04/B08 em refletância. */
  pixels: [{ B04: 0.1, B08: 0.4 }] as Pixel[],
  processStatus: 200,
  failSecondCatalogPage: false,
  calls: [] as ProcessCall[],
  catalogCalls: 0,
};

function reset(scenes: Scene[]) {
  plan.ouro = false;
  auth.user = { id: "u1" };
  auth.error = null;
  sky.catalogCalls = 0;
  sky.scenes = scenes;
  sky.pixels = [{ B04: 0.1, B08: 0.4 }];
  sky.processStatus = 200;
  sky.failSecondCatalogPage = false;
  sky.calls = [];
  Deno.env.delete("PLANET_API_KEY");
}

/** Roda o evalscript com as regras de sampleType do Sentinel Hub. */
function renderPng(
  evalscript: string,
  hasData: boolean,
  pixels: Pixel[],
): Uint8Array {
  const { setup, evaluatePixel } = new Function(
    `${evalscript}\nreturn { setup, evaluatePixel };`,
  )();
  const output = setup().output;
  const scale = (output.sampleType ?? "AUTO") === "AUTO" ? 255 : 1;
  const png = new PNG({ width: pixels.length + 1, height: 1 });
  // O último pixel fica fora do talhão: dataMask 0 e bandas zeradas.
  [...pixels, null].forEach((pixel, index) => {
    const sample = pixel && hasData
      ? { SCL: 4, ...pixel, dataMask: 1 }
      : { B04: 0, B08: 0, SCL: 0, dataMask: 0 };
    const out = (evaluatePixel(sample) as number[]).map((value) =>
      Math.max(0, Math.min(255, Math.round(value * scale)))
    );
    const rgba = output.bands === 1
      ? [out[0], out[0], out[0], 255]
      : [out[0], out[1], out[2], out[3] ?? 255];
    rgba.forEach((value, band) => png.data[index * 4 + band] = value);
  });
  return new Uint8Array(PNG.sync.write(png));
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status });

globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
  const url = String(input);
  if (url.includes("openid-connect/token")) {
    return json({ access_token: "t", expires_in: 3600 });
  }
  if (url.includes("api.planet.com")) {
    return json({
      features: [{ properties: { acquired: "2026-12-10T13:00:00Z" } }],
    });
  }
  const body = JSON.parse(String(init?.body));
  if (url.endsWith("/catalog/1.0.0/search")) {
    sky.catalogCalls++;
    if (body.next) return json({ error: "instável" }, 503);
    const max = Number(/< (\d+)/.exec(body.filter)![1]);
    return json({
      features: sky.scenes.filter((scene) => scene.cloud < max).map((scene) => ({
        properties: {
          datetime: `${scene.date}T13:40:00Z`,
          "eo:cloud_cover": scene.cloud,
        },
      })),
      links: sky.failSecondCatalogPage
        ? [{ rel: "next", body: { next: 50 } }]
        : [],
    });
  }
  if (url.endsWith("/process")) {
    const filter = body.input.data[0].dataFilter;
    const date = filter.timeRange.from.slice(0, 10);
    sky.calls.push({
      date,
      stats: !body.evalscript.includes("bands: 4"),
      cloudMax: filter.maxCloudCoverage,
    });
    if (sky.processStatus !== 200) return json({}, sky.processStatus);
    const covering = sky.scenes.find((scene) =>
      scene.date === date && !scene.noData &&
      scene.cloud <= filter.maxCloudCoverage
    );
    const png = renderPng(
      body.evalscript,
      covering !== undefined,
      covering?.pixels ?? sky.pixels,
    );
    return new Response(png.slice().buffer);
  }
  throw new Error(`rede não prevista: ${url}`);
}) as typeof fetch;

async function call(
  extra: Record<string, unknown> = {},
  headers: Record<string, string> = { Authorization: "Bearer jwt" },
) {
  const res = await ndviHandler()(
    new Request("http://local/ndvi-fetch", {
      method: "POST",
      headers,
      body: JSON.stringify({
        area_id: "F1",
        bbox: [-50.01, -20.01, -50, -20],
        ...extra,
      }),
    }),
  );
  return { status: res.status, body: await res.json() };
}

function opaquePixels(base64: string): number {
  const { data } = PNG.sync.read(Buffer.from(base64, "base64"));
  let count = 0;
  for (let i = 3; i < data.length; i += 4) if (data[i] > 0) count++;
  return count;
}

const DECEMBER: Scene[] = [
  { date: "2026-12-16", cloud: 50 },
  { date: "2026-12-13", cloud: 40 },
  { date: "2026-12-11", cloud: 30 },
  { date: "2026-12-08", cloud: 20 },
  { date: "2026-12-06", cloud: 10 },
];

Deno.test("item 5: cenas próximas não se eliminam em cadeia", async () => {
  reset(DECEMBER);
  const { body } = await call();
  const dates: string[] = body.available_dates;
  assert(dates.length >= 3, `só sobrou ${dates}`);
  assert(dates[0] >= "2026-12-11", `lista parou em ${dates[0]}`);
  assertEquals(dates, [...dates].sort().reverse());
});

Deno.test("item 5: cena nova só mexe na própria janela de 5 dias", async () => {
  for (let day = 17; day <= 26; day++) {
    reset(DECEMBER);
    const before: string[] = (await call()).body.available_dates;
    reset([{ date: `2026-12-${day}`, cloud: 1 }, ...DECEMBER]);
    const after: string[] = (await call()).body.available_dates;
    const lost = before.filter((date) => !after.includes(date));
    assert(lost.length <= 1, `dia ${day} eliminou ${lost}`);
    for (const date of lost) assert(day - Number(date.slice(8)) < 5);
  }
});

Deno.test("item 5: data fora da lista, mas com cena, continua abrindo", async () => {
  reset(DECEMBER);
  for (const { date } of DECEMBER) {
    const { status, body } = await call({ date, source: "sentinel" });
    assertEquals([date, status, body.date], [date, 200, date]);
  }
});

Deno.test("item 5: mesma data em dois tiles aparece uma vez, com a menor nuvem", async () => {
  reset([
    { date: "2026-12-16", cloud: 60 },
    { date: "2026-12-16", cloud: 5 },
  ]);
  plan.ouro = true;
  const { body } = await call();
  assertEquals(body.available_dates, ["2026-12-16"]);
  // Pela cena de 5% a imagem sai refinada; pela de 60% não sairia.
  assertEquals(body.source, "sentinel_refined");
});

Deno.test("item 4: Ouro em data nublada recebe NDVI padrão, não imagem vazia", async () => {
  reset([{ date: "2026-12-16", cloud: 55 }]);
  plan.ouro = true;
  const { status, body } = await call({ date: "2026-12-16", source: "sentinel" });
  assertEquals(status, 200);
  assert(opaquePixels(body.image_base64) > 0, "imagem vazia");
  assertEquals(body.source, "sentinel");
});

Deno.test("item 4: Ouro em data limpa continua refinado", async () => {
  reset([{ date: "2026-12-16", cloud: 12 }]);
  plan.ouro = true;
  const { body } = await call({ date: "2026-12-16", source: "sentinel" });
  assertEquals(body.source, "sentinel_refined");
  assert(opaquePixels(body.image_base64) > 0);
});

Deno.test("item 4: sem data pedida, cena sem pixel no talhão é pulada", async () => {
  reset([
    { date: "2026-12-16", cloud: 5, noData: true },
    { date: "2026-12-06", cloud: 5 },
  ]);
  const { body } = await call();
  assertEquals(body.date, "2026-12-06");
  assertEquals(body.available_dates, ["2026-12-06"]);
});

Deno.test("item 4: data pedida sem pixel no talhão responde que não há cena", async () => {
  for (const ouro of [false, true]) {
    reset([{ date: "2026-12-16", cloud: 5, noData: true }]);
    plan.ouro = ouro;
    const { status, body } = await call({
      date: "2026-12-16",
      source: "sentinel",
    });
    assertEquals([status, body.error], [404, "requested_date_unavailable"]);
  }
});

Deno.test("item 4: período todo sem pixel é falta de cena, não falha", async () => {
  reset([{ date: "2026-12-16", cloud: 5, noData: true }]);
  const { status, body } = await call();
  assertEquals([status, body.sentinel_degraded_reason], [404, "cdse_no_scenes"]);
});

Deno.test("item 6: estatísticas são o NDVI real e ignoram fora do talhão", async () => {
  reset([{ date: "2026-12-16", cloud: 5 }]);
  // NDVI 0,6 · 0,2 · -0,1
  sky.pixels = [
    { B04: 0.1, B08: 0.4 },
    { B04: 0.2, B08: 0.3 },
    { B04: 0.11, B08: 0.09 },
  ];
  const { body } = await call();
  assertAlmostEquals(body.ndvi_max, 0.6, 0.01);
  assertAlmostEquals(body.ndvi_min, -0.1, 0.01);
  assertAlmostEquals(body.ndvi_mean, 0.7 / 3, 0.01);
});

Deno.test("falha passageira nunca vira 'não há cena' definitivo", async () => {
  for (const source of ["sentinel", "auto"]) {
    reset([{ date: "2026-12-16", cloud: 55 }]);
    plan.ouro = true;
    sky.processStatus = 429;
    Deno.env.set("PLANET_API_KEY", "k");
    const { status, body } = await call({ date: "2026-12-16", source });
    assertEquals(
      [source, status, body.error, body.sentinel_degraded_reason],
      [source, 404, "no_images_available", "cdse_process_failed"],
    );
  }
});

Deno.test("catálogo incompleto não afirma que a data não existe", async () => {
  reset([{ date: "2026-12-16", cloud: 5 }]);
  sky.failSecondCatalogPage = true;
  const { body } = await call({ date: "2026-11-01", source: "sentinel" });
  assertEquals(body.error, "no_images_available");
  assertEquals(body.sentinel_degraded_reason, "cdse_catalog_failed");
});

Deno.test("data que o catálogo completo não tem continua sendo 404 explícito", async () => {
  reset(DECEMBER);
  const { status, body } = await call({ date: "2026-11-01", source: "sentinel" });
  assertEquals([status, body.error], [404, "requested_date_unavailable"]);
});

const CLEAR: Pixel = { B04: 0.1, B08: 0.4 }; // NDVI 0,6
/** Nuvem reflete igual nas duas bandas: sem máscara viraria NDVI 0. */
const cloudPixel = (SCL = 9): Pixel => ({ B04: 0.5, B08: 0.5, SCL });

Deno.test("nuvem: fica fora da média e transparente na imagem", async () => {
  for (const scl of [3, 8, 9, 10]) {
    reset([{ date: "2026-12-16", cloud: 60 }]);
    sky.pixels = [CLEAR, CLEAR, CLEAR, cloudPixel(scl)];
    const { body } = await call();
    assertAlmostEquals(body.ndvi_mean, 0.6, 0.01, `SCL ${scl}`);
    assertAlmostEquals(body.ndvi_min, 0.6, 0.01, `SCL ${scl}`);
    assertEquals(opaquePixels(body.image_base64), 3, `SCL ${scl}`);
    // 25% do talhão, não os 60% da cena.
    assertEquals(body.cloud_coverage, 25, `SCL ${scl}`);
  }
});

Deno.test("nuvem: solo e pixel não classificado contam como lavoura", async () => {
  for (const scl of [2, 4, 5, 6, 7]) {
    reset([{ date: "2026-12-16", cloud: 60 }]);
    sky.pixels = [{ ...CLEAR, SCL: scl }];
    const { body } = await call();
    assertEquals([scl, body.cloud_coverage], [scl, 0]);
    assertEquals(opaquePixels(body.image_base64), 1);
  }
});

Deno.test("nuvem: cena limpa em volta não salva talhão encoberto", async () => {
  // Um pixel livre em dez: 90% do talhão sob nuvem.
  const covered = [CLEAR, ...Array.from({ length: 9 }, () => cloudPixel())];
  for (const pixels of [[cloudPixel()], covered]) {
    reset([
      { date: "2026-12-16", cloud: 5, pixels },
      { date: "2026-12-06", cloud: 5 },
    ]);
    const latest = await call();
    assertEquals(latest.body.date, "2026-12-06");
    assertEquals(latest.body.available_dates, ["2026-12-06"]);

    const asked = await call({ date: "2026-12-16", source: "sentinel" });
    assertEquals(
      [asked.status, asked.body.error],
      [404, "requested_date_unavailable"],
    );
  }
});

Deno.test("nuvem: após cinco datas encobertas vai à cena mais limpa", async () => {
  const pixels = [cloudPixel()];
  const day = (n: number) =>
    new Date(Date.UTC(2026, 11, 16 - n * 5)).toISOString().slice(0, 10);
  reset([
    ...[0, 1, 2, 3, 4, 5, 6].map((n) => ({ date: day(n), cloud: 70, pixels })),
    { date: day(7), cloud: 3 },
  ]);
  const { body } = await call();
  assertEquals(body.date, day(7));
  assertEquals(sky.calls.filter((item) => !item.stats).length, 6);
});

Deno.test("cota: Ouro gasta o mesmo que o plano padrão", async () => {
  for (const ouro of [false, true]) {
    reset(DECEMBER);
    plan.ouro = ouro;
    const { body } = await call();
    assertEquals(body.date, body.available_dates[0]);
    assertEquals([ouro, sky.catalogCalls, sky.calls.length], [ouro, 1, 2]);
  }
});

Deno.test("cota: limite de uso do satélite interrompe as tentativas", async () => {
  reset(DECEMBER);
  sky.processStatus = 429;
  const { body } = await call({
    geometry: { type: "Polygon", coordinates: [[[-50, -20], [-50.01, -20]]] },
  });
  assertEquals(body.sentinel_degraded_reason, "cdse_process_failed");
  assertEquals(sky.calls.length, 1);
});

Deno.test("spectral_index roteia NDRE e NDMI evalscripts", async () => {
  reset(DECEMBER);
  const { status, body } = await call({
    area_id: "f1",
    bbox: [-50.0, -20.0, -49.99, -19.99],
    spectral_index: "ndre",
  });
  assertEquals(status, 200);
  assert(body.image_base64);
  assertEquals(body.spectral_index, "ndre");
  assertEquals(sky.calls.length >= 1, true);
});

Deno.test("resposta 200 ecoa spectral_index pedido", async () => {
  reset(DECEMBER);
  for (const spectral_index of ["ndvi", "ndre", "ndmi"] as const) {
    const { status, body } = await call({
      area_id: "f1",
      bbox: [-50.0, -20.0, -49.99, -19.99],
      spectral_index,
    });
    assertEquals(status, 200);
    assertEquals(body.spectral_index, spectral_index);
  }
});

const moistureClear: Pixel = {
  B04: 0.1,
  B05: 0.2,
  B08: 0.5,
  B11: 0.3,
  SCL: 4,
};

Deno.test("nuvem NDRE e NDMI: pixel encoberto fica transparente na imagem", async () => {
  for (const spectral_index of ["ndre", "ndmi"] as const) {
    for (const scl of [3, 8, 9, 10]) {
      reset([{ date: "2026-12-16", cloud: 60 }]);
      sky.pixels = [
        moistureClear,
        moistureClear,
        moistureClear,
        { B04: 0.5, B05: 0.5, B08: 0.5, B11: 0.5, SCL: scl },
      ];
      const { body } = await call({ spectral_index });
      assertEquals(body.spectral_index, spectral_index);
      assertEquals(opaquePixels(body.image_base64), 3, `${spectral_index} SCL ${scl}`);
      assertEquals(body.cloud_coverage, 25, `${spectral_index} SCL ${scl}`);
    }
  }
});

Deno.test("handler expõe NDRE_EVALSCRIPT e NDMI_EVALSCRIPT", () => {
  const src = Deno.readTextFileSync(
    new URL("./index.ts", import.meta.url),
  );
  assert(src.includes("NDRE_EVALSCRIPT"));
  assert(src.includes("NDMI_EVALSCRIPT"));
  assert(src.includes("parseSpectralIndex"));
});

Deno.test("login: sem usuário não consulta o satélite", async () => {
  const cases: [Record<string, string>, number | undefined, number][] = [
    [{}, undefined, 401],
    [{ Authorization: "Bearer anon" }, 403, 401],
    [{ Authorization: "Bearer jwt" }, 503, 503],
    [{ Authorization: "Bearer jwt" }, 0, 503],
  ];
  for (const [headers, authStatus, expected] of cases) {
    reset(DECEMBER);
    auth.user = null;
    auth.error = authStatus === undefined ? null : { status: authStatus };
    const { status } = await call({}, headers);
    assertEquals([authStatus, status], [authStatus, expected]);
    assertEquals([sky.catalogCalls, sky.calls.length], [0, 0]);
  }
});
