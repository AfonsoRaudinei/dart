/** 90 dias em milissegundos. */
export const REVIEW_PUSH_COOLDOWN_MS = 90 * 24 * 60 * 60 * 1000;

export type ReviewPushEligibilityInput = {
  completedVisits: number;
  lastNativeAttemptAt: string | Date | null | undefined;
  lastPushSentAt: string | Date | null | undefined;
  storeListingOpenedAt: string | Date | null | undefined;
  hasIosToken: boolean;
  now?: Date | number;
};

function toMillis(value: string | Date | number | null | undefined): number | null {
  if (value == null) return null;
  if (typeof value === "number") {
    return Number.isFinite(value) ? value : null;
  }
  const ms = value instanceof Date ? value.getTime() : Date.parse(String(value));
  return Number.isFinite(ms) ? ms : null;
}

function ageAtLeastCooldown(
  at: string | Date | null | undefined,
  nowMs: number,
): boolean {
  const ms = toMillis(at);
  if (ms == null) return false;
  return nowMs - ms >= REVIEW_PUSH_COOLDOWN_MS;
}

function missingOrAged(
  at: string | Date | null | undefined,
  nowMs: number,
): boolean {
  if (at == null || at === "") return true;
  return ageAtLeastCooldown(at, nowMs);
}

/** Envia o push de avaliação só quando todas as regras passam. */
export function shouldSendReviewPush(
  input: ReviewPushEligibilityInput,
): boolean {
  if (input.completedVisits < 2) return false;
  if (!input.hasIosToken) return false;

  const nowMs = toMillis(input.now ?? Date.now()) ?? Date.now();
  if (!ageAtLeastCooldown(input.lastNativeAttemptAt, nowMs)) return false;
  if (!missingOrAged(input.lastPushSentAt, nowMs)) return false;
  if (!missingOrAged(input.storeListingOpenedAt, nowMs)) return false;
  return true;
}
