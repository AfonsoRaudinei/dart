// Aviso remoto de pin novo. O dono chama depois do upsert.
// Segredos: APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY (.p8),
// APNS_BUNDLE_ID, APNS_USE_SANDBOX (true só no sandbox da Apple).
// Sem a chave, responde skipped e não marca o pin como enviado.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { importPKCS8, SignJWT } from "https://esm.sh/jose@5.9.6";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
};

const title = "SoloForte";
const body = "Chegou um ponto novo no mapa.";

let cachedJwt = "";
let cachedUntil = 0;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: cors });
  }

  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.toLowerCase().startsWith("bearer ")) {
    return json({ error: "unauthorized" }, 401);
  }

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !anon || !service) {
    return json({ error: "config" }, 500);
  }

  let occurrenceId = "";
  try {
    const payload = await req.json();
    occurrenceId = String(payload?.occurrence_id ?? "").trim();
  } catch {
    occurrenceId = "";
  }
  if (!occurrenceId) {
    return json({ error: "occurrence_id" }, 400);
  }

  const userClient = createClient(url, anon, {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser();
  const userId = userData.user?.id ?? "";
  if (userError || !userId) {
    return json({ error: "unauthorized" }, 401);
  }

  const admin = createClient(url, service, {
    auth: { persistSession: false },
  });

  const { data: occurrence, error: occError } = await admin
    .from("occurrences")
    .select("id, user_id, deleted_at, latitude, longitude")
    .eq("id", occurrenceId)
    .maybeSingle();
  if (occError || !occurrence) {
    return json({ error: "not_found" }, 404);
  }
  if (occurrence.user_id !== userId) {
    return json({ error: "forbidden" }, 403);
  }
  if (occurrence.deleted_at) {
    return json({ sent: 0, skipped: "deleted" });
  }

  const { data: already } = await admin
    .from("pin_push_sent")
    .select("occurrence_id")
    .eq("occurrence_id", occurrenceId)
    .maybeSingle();
  if (already) {
    return json({ sent: 0, skipped: "already" });
  }

  const apns = readApnsConfig();
  if (!apns) {
    return json({ sent: 0, skipped: "apns_not_configured" });
  }

  const { data: recipients, error: recError } = await admin.rpc(
    "shared_pin_push_recipients",
    { p_occurrence_id: occurrenceId },
  );
  if (recError) {
    return json({ error: "recipients" }, 500);
  }

  const userIds = Array.from(
    new Set(
      (recipients ?? [])
        .map((row: { user_id?: string }) => String(row.user_id ?? ""))
        .filter((id: string) => id.length > 0 && id !== userId),
    ),
  );
  if (userIds.length === 0) {
    await markSent(admin, occurrenceId);
    return json({ sent: 0, skipped: "no_recipients" });
  }

  const { data: devices, error: deviceError } = await admin
    .from("user_push_devices")
    .select("user_id, token")
    .eq("platform", "ios")
    .in("user_id", userIds);
  if (deviceError) {
    return json({ sent: 0, skipped: "devices_error" });
  }

  const tokens = (devices ?? [])
    .map((row: { user_id?: string; token?: string }) => ({
      userId: String(row.user_id ?? ""),
      token: String(row.token ?? "").trim(),
    }))
    .filter((row) => row.token.length > 0);

  if (tokens.length === 0) {
    await markSent(admin, occurrenceId);
    return json({ sent: 0, skipped: "no_devices" });
  }

  const jwt = await apnsJwt(apns);
  const focus = focusPayload(occurrence.latitude, occurrence.longitude);
  let sent = 0;
  for (const device of tokens) {
    const status = await sendApns(apns, jwt, device.token, occurrenceId, focus);
    if (status === 200) sent += 1;
    if (status === 410) {
      await admin
        .from("user_push_devices")
        .delete()
        .eq("user_id", device.userId)
        .eq("token", device.token);
    }
  }

  if (sent === 0) {
    return json({ sent: 0, skipped: "apns_failed" });
  }
  await markSent(admin, occurrenceId);
  return json({ sent });
});

function readApnsConfig(): {
  keyId: string;
  teamId: string;
  privateKey: string;
  bundleId: string;
  host: string;
} | null {
  const keyId = (Deno.env.get("APNS_KEY_ID") ?? "").trim();
  const teamId = (Deno.env.get("APNS_TEAM_ID") ?? "").trim();
  const privateKey = (Deno.env.get("APNS_PRIVATE_KEY") ?? "")
    .replace(/\\n/g, "\n")
    .trim();
  const bundleId = (Deno.env.get("APNS_BUNDLE_ID") ??
    "com.soloforte.soloforteApp").trim();
  if (!keyId || !teamId || !privateKey.includes("BEGIN")) return null;
  const sandbox = (Deno.env.get("APNS_USE_SANDBOX") ?? "").trim() === "true";
  return {
    keyId,
    teamId,
    privateKey,
    bundleId,
    host: sandbox ? "https://api.sandbox.push.apple.com" : "https://api.push.apple.com",
  };
}

async function apnsJwt(config: {
  keyId: string;
  teamId: string;
  privateKey: string;
}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedJwt && cachedUntil > now + 60) return cachedJwt;
  const key = await importPKCS8(config.privateKey, "ES256");
  cachedJwt = await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: config.keyId })
    .setIssuer(config.teamId)
    .setIssuedAt(now)
    .sign(key);
  cachedUntil = now + 50 * 60;
  return cachedJwt;
}

async function sendApns(
  config: { host: string; bundleId: string },
  jwt: string,
  token: string,
  occurrenceId: string,
  focus: string,
): Promise<number> {
  const response = await fetch(`${config.host}/3/device/${token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${jwt}`,
      "apns-topic": config.bundleId,
      "apns-push-type": "alert",
      "apns-priority": "10",
    },
    body: JSON.stringify({
      aps: {
        alert: { title, body },
        sound: "default",
      },
      occurrence_id: occurrenceId,
      pin: focus,
    }),
  });
  return response.status;
}

function focusPayload(latitude: unknown, longitude: unknown): string {
  const lat = Number(latitude);
  const lng = Number(longitude);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return "";
  if (lat === 0 && lng === 0) return "";
  if (Math.abs(lat) > 90 || Math.abs(lng) > 180) return "";
  return `/map?modo=foco&lat=${lat.toFixed(6)}&lng=${lng.toFixed(6)}`;
}

async function markSent(
  admin: ReturnType<typeof createClient>,
  occurrenceId: string,
): Promise<void> {
  await admin.from("pin_push_sent").upsert({
    occurrence_id: occurrenceId,
    sent_at: new Date().toISOString(),
  });
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}
