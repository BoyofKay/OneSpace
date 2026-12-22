import {
  appleEvidence,
  playEvidence,
} from "../functions/onespace-store-receipt/store.ts";

const owner = "11111111-1111-4111-8111-111111111111";
const now = Date.parse("2026-12-22T12:00:00Z");
const end = now + 86400000;
const play = {
  subscriptionState: "SUBSCRIPTION_STATE_ACTIVE",
  externalAccountIdentifiers: { obfuscatedExternalAccountId: owner },
  startTime: new Date(now - 86400000).toISOString(),
  lineItems: [{
    productId: "onespace.annual",
    autoRenewingPlan: { autoRenewEnabled: true },
    expiryTime: new Date(end).toISOString(),
  }],
};
const apple = {
  appAccountToken: owner,
  productId: "onespace.monthly",
  bundleId: "com.onespace.onespace",
  originalTransactionId: "123",
  purchaseDate: now - 2000,
  expiresDate: end,
  environment: "Production",
};
const renewal = { autoRenewStatus: 1, originalTransactionId: "123" };
function assert(b: boolean) {
  if (!b) throw Error("Expectation failed");
}
function rejected(f: () => unknown) {
  try {
    f();
  } catch {
    return;
  }
  throw Error("Invalid purchase accepted");
}
Deno.test("Play cancellation keeps prepaid access but removes renewal", () => {
  const v = playEvidence(
    { ...play, subscriptionState: "SUBSCRIPTION_STATE_CANCELED" },
    "test",
    now,
  );
  assert(!v.p_renew && v.p_plan === "annual" && Date.parse(v.p_end) === end);
});
Deno.test("Play grace and account hold take different paths", () => {
  for (const state of ["IN_GRACE_PERIOD", "ON_HOLD", "EXPIRED", "PAUSED"]) {
    const v = playEvidence(
      { ...play, subscriptionState: "SUBSCRIPTION_STATE_" + state },
      "test",
      now,
    );
    assert(Date.parse(v.p_end) === (state === "IN_GRACE_PERIOD" ? end : now));
  }
});
Deno.test("Unconfirmed, anonymous, wrong product or QA Play records fail", () => {
  for (
    const v of [
      { subscriptionState: "SUBSCRIPTION_STATE_PENDING" },
      { testPurchase: {} },
      { externalAccountIdentifiers: {} },
      { lineItems: [{ ...play.lineItems[0], productId: "fake" }] },
    ]
  ) {
    rejected(() => playEvidence({ ...play, ...v }, "test", now));
  }
});
Deno.test("Apple grants purchased or grace period only", () => {
  const paid = appleEvidence(apple, renewal, 1, now);
  assert(
    paid.p_renew && paid.p_plan === "monthly" && Date.parse(paid.p_end) === end,
  );
  const grace = appleEvidence(
    apple,
    { ...renewal, gracePeriodExpiresDate: end + 1000 },
    4,
    now,
  );
  assert(Date.parse(grace.p_end) === end + 1000);
  for (const status of [2, 3, 5]) {
    assert(
      Date.parse(appleEvidence(apple, renewal, status, now).p_end) === now,
    );
  }
  assert(
    !appleEvidence({ ...apple, revocationDate: now }, renewal, 1, now).p_renew,
  );
});
Deno.test("Apple rejects wrong renewal, account, environment, bundle or product", () => {
  for (
    const v of [
      { originalTransactionId: "567" },
      { appAccountToken: "" },
      { environment: "Sandbox" },
      { bundleId: "com.onespace.onespace.qa" },
      { productId: "invalid" },
    ]
  ) {
    rejected(() => appleEvidence({ ...apple, ...v }, renewal, 1, now));
  }
});
