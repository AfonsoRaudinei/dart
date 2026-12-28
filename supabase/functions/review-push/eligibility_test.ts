import { assertEquals } from "https://deno.land/std@0.168.0/testing/asserts.ts";
import {
  REVIEW_PUSH_COOLDOWN_MS,
  shouldSendReviewPush,
} from "./eligibility.ts";

const NOW = new Date("2026-12-28T12:00:00.000Z");

function daysAgo(days: number): string {
  return new Date(NOW.getTime() - days * 24 * 60 * 60 * 1000).toISOString();
}

function base(
  overrides: Partial<Parameters<typeof shouldSendReviewPush>[0]> = {},
) {
  return {
    completedVisits: 2,
    lastNativeAttemptAt: daysAgo(90),
    lastPushSentAt: null,
    storeListingOpenedAt: null,
    hasIosToken: true,
    now: NOW,
    ...overrides,
  };
}

Deno.test("menos de 2 visitas não envia", () => {
  assertEquals(shouldSendReviewPush(base({ completedVisits: 1 })), false);
});

Deno.test("tentativa nativa há 89 dias não envia", () => {
  assertEquals(
    shouldSendReviewPush(base({ lastNativeAttemptAt: daysAgo(89) })),
    false,
  );
});

Deno.test("tentativa nativa há 90 dias envia", () => {
  assertEquals(
    shouldSendReviewPush(base({ lastNativeAttemptAt: daysAgo(90) })),
    true,
  );
  assertEquals(REVIEW_PUSH_COOLDOWN_MS, 90 * 24 * 60 * 60 * 1000);
});

Deno.test("push enviado há 10 dias não envia", () => {
  assertEquals(
    shouldSendReviewPush(base({ lastPushSentAt: daysAgo(10) })),
    false,
  );
});

Deno.test("ficha da loja aberta há 10 dias não envia", () => {
  assertEquals(
    shouldSendReviewPush(base({ storeListingOpenedAt: daysAgo(10) })),
    false,
  );
});

Deno.test("sem data da tentativa nativa não envia", () => {
  assertEquals(
    shouldSendReviewPush(base({ lastNativeAttemptAt: null })),
    false,
  );
});

Deno.test("sem token iOS não envia", () => {
  assertEquals(shouldSendReviewPush(base({ hasIosToken: false })), false);
});

Deno.test("caminho feliz envia", () => {
  assertEquals(shouldSendReviewPush(base()), true);
});
