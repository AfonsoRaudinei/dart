// Push de avaliação na App Store. Cron diário chama com x-review-push-secret.
// Segredos: REVIEW_PUSH_SECRET, APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY (.p8),
// APNS_BUNDLE_ID, APNS_USE_SANDBOX (true só no sandbox da Apple).
// Sem a chave APNs, responde skipped e não marca last_push_sent_at.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { importPKCS8, SignJWT } from "https://esm.sh/jose@5.9.6";
import { shouldSendReviewPush } from "./eligibility.ts";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-review-push-secret",
};

const title = "SoloForte";
const body = "Está gostando do SoloForte? Sua avaliação ajuda muito.";

let cachedJwt = "";
let cachedUntil = 0;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: cors });
  }

  const expected = (Deno.env.get("REVIEW_PUSH_SECRET") ?? "").trim();
  const got = (req.headers.get("x-review-push-secret") ?? "").trim();
  if (!expected || got !== expected) {
    return json({ error: "unauthorized" }, 401);
  }

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !service) {
    return json({ error: "config" }, 500);
  }

  const apns = readApnsConfig();
  if (!apns) {
    return json({ sent: 0, skipped: "apns_not_configured" });
  }

  const admin = createClient(url, service, {
    auth: { persistSession: false },
  });

  const { data: prompts, error: promptError } = await admin
    .from("user_review_prompts")
    .select(
      "user_id, completed_visits, last_native_attempt_at, last_push_sent_at, store_listing_opened_at",
    );
  if (promptError) {
    return json({ error: "prompts" }, 500);
  }

  const { data: devices, error: deviceError } = await admin
    .from("user_push_devices")
    .select("user_id, token")
    .eq("platform", "ios");
  if (deviceError) {
    return json({ sent: 0, skipped: "devices_error" });
  }

  const tokensByUser = new Map<string, string[]>();
  for (const row of devices ?? []) {
    const userId = String(row.user_id ?? "").trim();
    const token = String(row.token ?? "").trim();
    if (!userId || !token) continue;
    const list = tokensByUser.get(userId) ?? [];
    list.push(token);
    tokensByUser.set(userId, list);
  }

  const jwt = await apnsJwt(apns);
  const now = new Date();
  let sent = 0;

  for (const prompt of prompts ?? []) {
    const userId = String(prompt.user_id ?? "").trim();
    if (!userId) continue;
    const tokens = tokensByUser.get(userId) ?? [];
    if (
      !shouldSendReviewPush({
        completedVisits: Number(prompt.completed_visits ?? 0),
        lastNativeAttemptAt: prompt.last_native_attempt_at,
        lastPushSentAt: prompt.last_push_sent_at,
        storeListingOpenedAt: prompt.store_listing_opened_at,
        hasIosToken: tokens.length > 0,
        now,
      })
    ) {
      continue;
    }

    let delivered = false;
    for (const token of tokens) {
      const status = await sendApns(apns, jwt, token);
      if (status === 200) delivered = true;
      if (status === 410) {
        await admin
          .from("user_push_devices")
          .delete()
          .eq("user_id", userId)
          .eq("token", token);
      }
    }

    if (!delivered) continue;

    await admin
      .from("user_review_prompts")
      .update({
        last_push_sent_at: now.toISOString(),
        updated_at: now.toISOString(),
      })
      .eq("user_id", userId);
    sent += 1;
  }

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
    host: sandbox
      ? "https://api.sandbox.push.apple.com"
      : "https://api.push.apple.com",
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
      review_store: "1",
    }),
  });
  return response.status;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}
