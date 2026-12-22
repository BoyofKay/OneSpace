// Inputs below are authoritative store responses obtained by the verifier,
// never a duration, product, user, renewal flag or price submitted by a phone.
const plans = new Map([["onespace.monthly", "monthly"], [
  "onespace.annual",
  "annual",
]]);
const iso = (at: number) => new Date(at).toISOString();
export type Evidence = {
  p_reference: string;
  p_store: "google" | "apple";
  p_account: string;
  p_plan: string;
  p_start: string;
  p_end: string;
  p_renew: boolean;
};
function evidence(
  store: Evidence["p_store"],
  ref: string,
  token: string | undefined,
  product: string | undefined,
  start: number,
  end: number,
  renew: boolean,
): Evidence {
  const plan = plans.get(product ?? "");
  if (
    !plan || !token ||
    !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(token) ||
    !ref || ref.length > 4096 || !Number.isFinite(start) ||
    !Number.isFinite(end)
  ) {
    throw Error("Invalid purchase");
  }
  return {
    p_store: store,
    p_reference: ref,
    p_account: token.toLowerCase(),
    p_plan: plan,
    p_start: iso(start),
    p_end: iso(end),
    p_renew: renew,
  };
}
export interface PlayResult {
  subscriptionState?: string;
  startTime?: string;
  testPurchase?: unknown;
  externalAccountIdentifiers?: { obfuscatedExternalAccountId?: string };
  lineItems?: {
    productId?: string;
    expiryTime?: string;
    autoRenewingPlan?: { autoRenewEnabled?: boolean };
  }[];
}
export function playEvidence(receipt: PlayResult, proof: string, now: number) {
  const state = receipt.subscriptionState?.replace(/^SUBSCRIPTION_STATE_/, "");
  const line = receipt.lineItems?.[0];
  if (
    receipt.testPurchase != null || !line || receipt.lineItems?.length !== 1 ||
    !line.autoRenewingPlan || !state ||
    !["ACTIVE", "CANCELED", "IN_GRACE_PERIOD", "EXPIRED", "ON_HOLD", "PAUSED"]
      .includes(state)
  ) {
    throw Error("No eligible purchase");
  }
  const access = ["ACTIVE", "IN_GRACE_PERIOD", "CANCELED"].includes(state);
  const expires = Date.parse(line.expiryTime ?? "");
  return evidence(
    "google",
    proof,
    receipt.externalAccountIdentifiers?.obfuscatedExternalAccountId,
    line.productId,
    Date.parse(receipt.startTime ?? ""),
    access ? expires : Math.min(now, expires),
    access && state !== "CANCELED" &&
      line.autoRenewingPlan.autoRenewEnabled === true,
  );
}
export interface AppleResult {
  appAccountToken?: string;
  productId?: string;
  bundleId?: string;
  originalTransactionId?: string;
  purchaseDate?: number;
  expiresDate?: number;
  revocationDate?: number;
  environment?: string;
}
export function appleEvidence(
  tx: AppleResult,
  renewal: {
    autoRenewStatus?: number;
    gracePeriodExpiresDate?: number;
    originalTransactionId?: string;
  },
  status: number,
  now: number,
) {
  if (
    tx.environment !== "Production" ||
    tx.bundleId !== "com.onespace.onespace" ||
    !tx.originalTransactionId ||
    tx.originalTransactionId !== renewal.originalTransactionId ||
    ![1, 2, 3, 4, 5].includes(status)
  ) throw Error("Transaction mismatch");
  const active = (status === 1 || status === 4) && !tx.revocationDate;
  const expires =
    (status === 4 ? renewal.gracePeriodExpiresDate : tx.expiresDate) ?? NaN;
  return evidence(
    "apple",
    tx.originalTransactionId,
    tx.appAccountToken,
    tx.productId,
    tx.purchaseDate ?? NaN,
    active ? expires : Math.min(tx.revocationDate ?? now, expires),
    active && renewal.autoRenewStatus === 1,
  );
}
