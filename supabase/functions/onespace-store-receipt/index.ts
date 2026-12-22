import {
  AppStoreServerAPIClient,
  Environment,
  SignedDataVerifier,
} from "npm:@apple/app-store-server-library@4.0.0";
import { GoogleAuth } from "npm:google-auth-library@11.4.1";
import { Buffer } from "node:buffer";
import { appleEvidence, playEvidence, type PlayResult } from "./store.ts";

const env = (name: string) => Deno.env.get(name)?.trim() ?? "";
const base = env("SUPABASE_URL"), service = env("SUPABASE_SERVICE_ROLE_KEY");
const json = (code: number, data: unknown) =>
  Response.json(data, {
    status: code,
    headers: { "Cache-Control": "no-store" },
  });
const bundle = "com.onespace.onespace", appleID = 6848156579;

// Endpoints are constant. Store references are opaque, never URLs.
async function verifyGoogle(proof: string) {
  const cred = JSON.parse(env("PLAY_BILLING_SERVICE_ACCOUNT_JSON"));
  if (cred.type !== "service_account") throw Error("Service account required");
  const auth = new GoogleAuth({
    credentials: {
      client_email: cred.client_email,
      private_key: cred.private_key,
    },
    scopes: ["https://www.googleapis.com/auth/androidpublisher"],
  });
  const token = await auth.getAccessToken();
  if (!token) throw Error("No token");
  const url =
    "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/live.onespace.app/purchases/subscriptionsv2/tokens/";
  const r = await fetch(url + encodeURIComponent(proof), {
    headers: { Authorization: "Bearer " + token },
    redirect: "error",
    signal: AbortSignal.timeout(10000),
  });
  if (!r.ok) throw Error("Store unavailable");
  return playEvidence(await r.json() as PlayResult, proof, Date.now());
}
async function verifyApple(proof: string) {
  if (!/^[0-9]{1,32}$/.test(proof)) throw Error("Invalid transaction");
  const prod = Environment.PRODUCTION;
  const roots = (JSON.parse(env("APPLE_ROOT_CERTIFICATES_BASE64")) as string[])
    .map((s) => Buffer.from(s, "base64"));
  if (!roots.length) throw Error("Missing root certificates");
  const client = new AppStoreServerAPIClient(
    env("APPLE_SUBSCRIPTION_PRIVATE_KEY").replaceAll("\\n", "\n"),
    env("APPLE_SUBSCRIPTION_KEY_ID"),
    env("APPLE_SUBSCRIPTION_ISSUER_ID"),
    bundle,
    prod,
  );
  const verify = new SignedDataVerifier(roots, true, prod, bundle, appleID);
  const response = await client.getAllSubscriptionStatuses(proof);
  if (
    response.appAppleId !== appleID || response.environment !== prod ||
    response.bundleId !== bundle
  ) {
    throw Error("Wrong application");
  }
  // Both durations are members of the same auto-renewable subscription group.
  const items = (response.data ?? []).filter((g) =>
    g.subscriptionGroupIdentifier === env("APPLE_SUBSCRIPTION_GROUP")
  )
    .flatMap((g) => g.lastTransactions ?? []);
  if (items.length !== 1) throw Error("Unexpected group");
  const item = items[0];
  const [tx, renew] = await Promise.all([
    verify.verifyAndDecodeTransaction(item.signedTransactionInfo ?? ""),
    verify.verifyAndDecodeRenewalInfo(item.signedRenewalInfo ?? ""),
  ]);
  return appleEvidence(tx, renew, Number(item.status), Date.now());
}
async function rpc(name: string, args: Record<string, unknown>) {
  const r = await fetch(base + "/rest/v1/rpc/" + name, {
    method: "POST",
    redirect: "error",
    headers: {
      Authorization: "Bearer " + service,
      apikey: service,
      "content-type": "application/json",
    },
    body: JSON.stringify(args),
    signal: AbortSignal.timeout(10000),
  });
  if (!r.ok) throw Error("Purchase record unavailable");
  return await r.json();
}
async function record(user: string, store: string, proof: string) {
  const checked = new Date().toISOString();
  if (
    !user || !["google", "apple"].includes(store) ||
    typeof proof !== "string" ||
    proof.length > 4096 || !proof || /[\s/\\]/.test(proof) || proof === "." ||
    proof === ".."
  ) throw Error("Invalid input");
  const verified = store === "google"
    ? await verifyGoogle(proof)
    : await verifyApple(proof);
  const saved = await rpc("record_subscription_receipt", {
    p_user: user,
    p_checked: checked,
    ...verified,
  });
  if (saved !== true) throw Error("Receipt rejected");
}
// Platform JWT validation stays enabled. Independently resolve the current user;
// the database checks the opaque purchase account as well as the user ID.
Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json(405, { verified: false });
  if (
    base !== "https://letcgxbnblohhfyeuigz.supabase.co" || !service ||
    env("ONESPACE_STORE_ENABLED") !== "true"
  ) return json(503, { verified: false });
  try {
    const auth = req.headers.get("Authorization") ?? "";
    if (auth === "Bearer " + service) {
      const due = await rpc("due_subscription_receipts", {}) as {
        user_id: string;
        store: string;
        store_reference: string;
      }[];
      let checked = 0;
      for (let i = 0; i < due.length; i += 5) {
        const results = await Promise.allSettled(
          due.slice(i, i + 5).map((p) =>
            record(p.user_id, p.store, p.store_reference)
          ),
        );
        checked += results.filter((r) => r.status === "fulfilled").length;
      }
      return json(checked === due.length ? 200 : 503, {
        checked,
        due: due.length,
      });
    }
    if (!auth.startsWith("Bearer ")) return json(401, { verified: false });
    const user = await fetch(base + "/auth/v1/user", {
      headers: { Authorization: auth, apikey: env("SUPABASE_ANON_KEY") },
      redirect: "error",
      signal: AbortSignal.timeout(8000),
    });
    if (!user.ok) return json(401, { verified: false });
    const { id } = await user.json();
    if (!id || Number(req.headers.get("content-length")) > 8192) {
      return json(400, { verified: false });
    }
    const { store, proof } = await req.json();
    await record(id, store, proof);
    return json(200, { verified: true });
  } catch {
    // Never expose transaction identifiers, receipts, server keys or store errors.
    return json(422, { verified: false });
  }
});
