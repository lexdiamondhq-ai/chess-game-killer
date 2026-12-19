import assert from "node:assert/strict";
import crypto from "node:crypto";
import { test } from "node:test";
import {
  CheckFailure,
  appAttestRoot,
  appStoreRoot,
  b64decode,
  b64encode,
  cborDecode,
  checkIntegrity,
  decodeIntegrity,
  parseCertificate,
  playSubscription,
  serviceAccount,
  verifyAssertion,
  verifyAttestation,
  verifyChain,
  verifyTransaction,
} from "../src/appcheck.js";
import { appStore, authority, cbor, googleAccount, phone } from "./mint.js";

const NOW = Date.UTC(2026, 11, 18, 12);
const APP_ID = "TEAM123456.com.chessgamekiller.app";
const BUNDLE = "com.chessgamekiller.app";
const PRODUCTS = ["com.chessgamekiller.app.premium.yearly", "com.chessgamekiller.app.premium.monthly"];
const text = (value) => new TextEncoder().encode(value);

async function failsWith(code, work) {
  await assert.rejects(work, (error) => error instanceof CheckFailure && error.code === code, `expected ${code}`);
}

// --- Apple's roots ---------------------------------------------------------------

test("Apple's two roots are the real ones: named as Apple names them, and signed by themselves", async () => {
  for (const [der, name, fingerprint] of [
    [appAttestRoot(), "Apple App Attestation Root CA", "1cb9823ba28ba6ad2d33a006941de2ae4f513ef1d4e831b9f7e0fa7b6242c932"],
    [appStoreRoot(), "Apple Root CA - G3", "63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179"],
  ]) {
    const x509 = new crypto.X509Certificate(Buffer.from(der));
    assert.match(x509.subject, new RegExp(`CN=${name}`));
    assert.equal(x509.verify(x509.publicKey), true, `${name} is signed by its own key`);
    assert.equal(crypto.createHash("sha256").update(der).digest("hex"), fingerprint);
    const parsed = parseCertificate(der);
    assert.equal(parsed.isCA, true);
    assert.deepEqual([...parsed.issuer], [...parsed.subject]);
  }
});

// --- Certificates ----------------------------------------------------------------

test("a chain is followed up to our own root, and only to it", async () => {
  const ca = authority(NOW);
  const device = phone(ca);
  const { attestation } = device.attest("challenge");
  const [leaf, intermediate] = cborDecode(attestation).attStmt.x5c;
  const chain = await verifyChain([leaf, intermediate], ca.root, NOW);
  assert.equal(chain.intermediate.isCA, true);

  const other = authority(NOW);
  await failsWith("bad_chain", () => verifyChain([leaf, intermediate], other.root, NOW));
  // Another authority with the same names, so only the signature tells them apart.
  await failsWith("bad_chain", () => verifyChain([leaf, other.intermediate], ca.root, NOW));
  await failsWith("bad_chain", () => verifyChain([leaf], ca.root, NOW));
  // A leaf can't stand in as an authority.
  await failsWith("bad_chain", () => verifyChain([leaf, leaf], ca.root, NOW));
});

test("a chain outside its dates is refused", async () => {
  const ca = authority(NOW);
  const [leaf, intermediate] = cborDecode(phone(ca).attest("c").attestation).attStmt.x5c;
  const twoYears = 2 * 365 * 24 * 60 * 60 * 1000;
  await failsWith("expired_chain", () => verifyChain([leaf, intermediate], ca.root, NOW + twoYears));
  await failsWith("expired_chain", () => verifyChain([leaf, intermediate], ca.root, NOW - twoYears));
});

test("a changed certificate no longer carries its signature", async () => {
  const ca = authority(NOW);
  const [leaf, intermediate] = cborDecode(phone(ca).attest("c").attestation).attStmt.x5c;
  const changed = new Uint8Array(leaf);
  changed[changed.length - 80] ^= 1;
  await failsWith("bad_chain", () => verifyChain([changed, intermediate], ca.root, NOW));
});

test("CBOR that isn't whole or is nested without end is refused, not followed", () => {
  const decoded = cborDecode(new Uint8Array(cbor({ a: "b", n: [new Uint8Array([1, 2])] })));
  assert.equal(decoded.a, "b");
  assert.deepEqual([...decoded.n[0]], [1, 2]);
  assert.throws(() => cborDecode(new Uint8Array([0xa1, 0x61])), CheckFailure);
  assert.throws(() => cborDecode(new Uint8Array(40).fill(0x81)), CheckFailure);
  assert.throws(() => cborDecode(new Uint8Array([0x01, 0x02])), CheckFailure);
});

// --- App Attest: a new key ---------------------------------------------------------

test("a real attestation is accepted and gives the key to keep", async () => {
  const ca = authority(NOW);
  const device = phone(ca);
  const { keyId, attestation } = device.attest("the-challenge");
  const kept = await verifyAttestation({ attestation, clientData: text("the-challenge"), keyId, appIds: [APP_ID], root: ca.root, now: NOW });
  assert.equal(kept.environment, "production");
  assert.ok(b64decode(kept.publicKey).length > 80);

  const dev = phone(ca, { development: true });
  const made = dev.attest("x");
  const keptDev = await verifyAttestation({ ...made, clientData: text("x"), appIds: [APP_ID], root: ca.root, now: NOW });
  assert.equal(keptDev.environment, "development");
});

test("an attestation is refused for another challenge, another app, another key or a strange root", async () => {
  const ca = authority(NOW);
  const device = phone(ca);
  const { keyId, attestation } = device.attest("the-challenge");
  const good = { attestation, clientData: text("the-challenge"), keyId, appIds: [APP_ID], root: ca.root, now: NOW };
  await failsWith("bad_nonce", () => verifyAttestation({ ...good, clientData: text("another") }));
  await failsWith("wrong_app", () => verifyAttestation({ ...good, appIds: ["TEAM123456.com.someone.else"] }));
  await failsWith("wrong_app", () => verifyAttestation({ ...good, appIds: [] }));
  await failsWith("bad_key", () => verifyAttestation({ ...good, keyId: phone(ca).keyId }));
  await failsWith("bad_chain", () => verifyAttestation({ ...good, root: authority(NOW).root }));
  // Apple's real root never signed the test authority.
  await failsWith("bad_chain", () => verifyAttestation({ ...good, root: undefined }));
  await failsWith("bad_attestation", () => verifyAttestation({ ...good, attestation: text("not cbor at all") }));
  await failsWith("bad_attestation", () => verifyAttestation({ ...good, attestation: new Uint8Array(cbor({ fmt: "none" })) }));
});

test("a key that has already signed something can't be attested as new", async () => {
  const ca = authority(NOW);
  const { keyId, attestation } = phone(ca).attest("c", { count: 3 });
  await failsWith("bad_counter", () =>
    verifyAttestation({ attestation, clientData: text("c"), keyId, appIds: [APP_ID], root: ca.root, now: NOW }),
  );
});

// --- App Attest: each request --------------------------------------------------------

async function attested() {
  const ca = authority(NOW);
  const device = phone(ca);
  const { keyId, attestation } = device.attest("c");
  const { publicKey } = await verifyAttestation({ attestation, clientData: text("c"), keyId, appIds: [APP_ID], root: ca.root, now: NOW });
  return { device, publicKey };
}

test("an assertion is accepted once, and its counter moves on", async () => {
  const { device, publicKey } = await attested();
  const first = await verifyAssertion({ assertion: device.assert("/talk\nabc"), clientData: text("/talk\nabc"), publicKey, appIds: [APP_ID], counter: 0 });
  assert.equal(first.counter, 1);
  const second = await verifyAssertion({ assertion: device.assert("/talk\ndef"), clientData: text("/talk\ndef"), publicKey, appIds: [APP_ID], counter: 1 });
  assert.equal(second.counter, 2);
});

test("an assertion sent again, for other data, for another app or by another key is refused", async () => {
  const { device, publicKey } = await attested();
  const assertion = device.assert("/talk\nabc");
  const good = { assertion, clientData: text("/talk\nabc"), publicKey, appIds: [APP_ID], counter: 0 };
  await verifyAssertion(good);
  await failsWith("replayed", () => verifyAssertion({ ...good, counter: 1 }));
  await failsWith("replayed", () => verifyAssertion({ ...good, counter: 7 }));
  await failsWith("bad_signature", () => verifyAssertion({ ...good, clientData: text("/talk\nxyz") }));
  await failsWith("wrong_app", () => verifyAssertion({ ...good, appIds: ["TEAM123456.com.someone.else"] }));
  const other = await attested();
  await failsWith("bad_signature", () => verifyAssertion({ ...good, publicKey: other.publicKey }));
  await failsWith("bad_assertion", () => verifyAssertion({ ...good, assertion: text("junk") }));
});

// --- Premium on iPhone: the App Store's signed transaction ---------------------------

const TRANSACTION = {
  bundleId: BUNDLE,
  productId: PRODUCTS[0],
  expiresDate: NOW + 30 * 24 * 60 * 60 * 1000,
  signedDate: NOW - 60_000,
  environment: "Production",
  type: "Auto-Renewable Subscription",
};

test("a live Premium transaction signed by the App Store is accepted", async () => {
  const store = appStore(NOW);
  const answer = await verifyTransaction({ jws: store.transaction(TRANSACTION), bundleId: BUNDLE, products: PRODUCTS, root: store.root, now: NOW });
  assert.deepEqual(answer, { expires: TRANSACTION.expiresDate, productId: PRODUCTS[0], environment: "Production" });
});

test("a transaction that ran out, was refunded, or is for another app or product is refused", async () => {
  const store = appStore(NOW);
  const check = (payload) => verifyTransaction({ jws: store.transaction(payload), bundleId: BUNDLE, products: PRODUCTS, root: store.root, now: NOW });
  await failsWith("expired", () => check({ ...TRANSACTION, expiresDate: NOW - 1 }));
  await failsWith("expired", () => check({ ...TRANSACTION, expiresDate: undefined }));
  await failsWith("revoked", () => check({ ...TRANSACTION, revocationDate: NOW - 5 }));
  await failsWith("wrong_app", () => check({ ...TRANSACTION, bundleId: "com.someone.else" }));
  await failsWith("wrong_product", () => check({ ...TRANSACTION, productId: "com.chessgamekiller.app.coins" }));
});

test("a transaction nobody at Apple signed is refused", async () => {
  const store = appStore(NOW);
  const good = { bundleId: BUNDLE, products: PRODUCTS, root: store.root, now: NOW };
  // Signed with some other key, though the certificates are the store's.
  const { privateKey } = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  await failsWith("bad_signature", () => verifyTransaction({ ...good, jws: store.transaction(TRANSACTION, { signWith: privateKey }) }));
  // The payload changed after signing.
  const [head, , signature] = store.transaction(TRANSACTION).split(".");
  const forged = Buffer.from(JSON.stringify({ ...TRANSACTION, expiresDate: NOW * 2 })).toString("base64url");
  await failsWith("bad_signature", () => verifyTransaction({ ...good, jws: `${head}.${forged}.${signature}` }));
  // A whole store of one's own (what Xcode's local testing makes): not under our root.
  await failsWith("bad_chain", () => verifyTransaction({ ...good, jws: appStore(NOW).transaction(TRANSACTION) }));
  await failsWith("bad_chain", () => verifyTransaction({ ...good, root: undefined, jws: store.transaction(TRANSACTION) }));
  // Certificates without Apple's marks (an App Attest chain, say) can't sign purchases.
  const plain = authority(NOW);
  const [leaf] = cborDecode(phone(plain).attest("c").attestation).attStmt.x5c;
  const header = { alg: "ES256", x5c: [leaf, plain.intermediate].map((bytes) => b64encode(bytes)) };
  const unsigned = `${Buffer.from(JSON.stringify(header)).toString("base64url")}.${Buffer.from(JSON.stringify(TRANSACTION)).toString("base64url")}`;
  await failsWith("bad_chain", () => verifyTransaction({ ...good, root: plain.root, jws: `${unsigned}.${Buffer.alloc(64).toString("base64url")}` }));
  await failsWith("bad_transaction", () => verifyTransaction({ ...good, jws: "not.a.jws" }));
  await failsWith("bad_transaction", () => verifyTransaction({ ...good, jws: "" }));
});

test("a year-long plan stays Premium after Apple renews its signing certificate", async () => {
  // Signed eleven months ago by a store whose certificates have since run out.
  const then = NOW - 330 * 24 * 60 * 60 * 1000;
  const store = appStore(then - 300 * 24 * 60 * 60 * 1000);
  const jws = store.transaction({ ...TRANSACTION, signedDate: then, expiresDate: NOW + 35 * 24 * 60 * 60 * 1000 });
  const answer = await verifyTransaction({ jws, bundleId: BUNDLE, products: PRODUCTS, root: store.root, now: NOW });
  assert.equal(answer.productId, PRODUCTS[0]);
});

// --- Android: Google's answers --------------------------------------------------------

/** Google, faked: counts sign-ins and answers each API with `answers`. */
function fakeGoogle(answers = {}) {
  const calls = [];
  const send = async (url, init = {}) => {
    calls.push({ url: String(url), init });
    if (String(url).startsWith("https://oauth2.googleapis.com/token")) {
      const assertion = new URLSearchParams(init.body).get("assertion");
      const claims = JSON.parse(Buffer.from(assertion.split(".")[1], "base64url").toString());
      assert.equal(claims.iss, "tests@example.iam.gserviceaccount.com");
      assert.match(claims.scope, /playintegrity/);
      return Response.json({ access_token: "google-access", expires_in: 3600 });
    }
    assert.equal(init.headers.authorization, "Bearer google-access");
    const answer = String(url).includes("playintegrity") ? answers.integrity : answers.subscription;
    return answer instanceof Response ? answer : Response.json(answer);
  };
  return { send, calls };
}

const VERDICT = {
  requestDetails: { requestPackageName: BUNDLE, requestHash: "the-hash", timestampMillis: String(NOW - 5000) },
  appIntegrity: { appRecognitionVerdict: "PLAY_RECOGNIZED", packageName: BUNDLE },
  deviceIntegrity: { deviceRecognitionVerdict: ["MEETS_DEVICE_INTEGRITY"] },
};

test("Google is asked to open a Play Integrity token, signed in as the service account", async () => {
  const account = serviceAccount({ GOOGLE_SERVICE_ACCOUNT_JSON: googleAccount() });
  const google = fakeGoogle({ integrity: { tokenPayloadExternal: VERDICT } });
  const verdict = await decodeIntegrity({ token: "integrity-token-from-play", packageName: BUNDLE, account, fetch: google.send, now: NOW });
  assert.deepEqual(verdict, VERDICT);
  const asked = google.calls.find((call) => call.url.includes("playintegrity"));
  assert.equal(asked.url, `https://playintegrity.googleapis.com/v1/${BUNDLE}:decodeIntegrityToken`);
  assert.deepEqual(JSON.parse(asked.init.body), { integrity_token: "integrity-token-from-play" });
  // The sign-in is kept: a second token doesn't sign in again.
  await decodeIntegrity({ token: "another-integrity-token", packageName: BUNDLE, account, fetch: google.send, now: NOW + 1000 });
  assert.equal(google.calls.filter((call) => call.url.includes("oauth2")).length, 1);
});

test("a token Google can't open is refused; Google being down is told apart", async () => {
  const account = serviceAccount({ GOOGLE_SERVICE_ACCOUNT_JSON: googleAccount() });
  const bad = fakeGoogle({ integrity: new Response("{}", { status: 400 }) });
  await failsWith("bad_integrity", () => decodeIntegrity({ token: "x".repeat(30), packageName: BUNDLE, account, fetch: bad.send, now: NOW }));
  const down = fakeGoogle({ integrity: new Response("{}", { status: 503 }) });
  await failsWith("google_failed", () => decodeIntegrity({ token: "x".repeat(30), packageName: BUNDLE, account, fetch: down.send, now: NOW }));
  assert.equal(serviceAccount({}), null);
  assert.equal(serviceAccount({ GOOGLE_SERVICE_ACCOUNT_JSON: "not json" }), null);
});

test("Google's verdict must be for our app, this request, fresh, the store's app and a real phone", () => {
  const rules = { packageName: BUNDLE, requestHash: "the-hash", now: NOW };
  checkIntegrity(VERDICT, rules);
  const refused = (code, verdict) => assert.throws(() => checkIntegrity(verdict, rules), (error) => error.code === code, code);
  refused("wrong_app", { ...VERDICT, requestDetails: { ...VERDICT.requestDetails, requestPackageName: "com.someone.else" } });
  refused("bad_nonce", { ...VERDICT, requestDetails: { ...VERDICT.requestDetails, requestHash: "another" } });
  refused("stale", { ...VERDICT, requestDetails: { ...VERDICT.requestDetails, timestampMillis: String(NOW - 3_600_000) } });
  refused("unknown_app", { ...VERDICT, appIntegrity: { appRecognitionVerdict: "UNRECOGNIZED_VERSION" } });
  refused("bad_device", { ...VERDICT, deviceIntegrity: { deviceRecognitionVerdict: ["MEETS_BASIC_INTEGRITY"] } });
  refused("bad_device", { ...VERDICT, deviceIntegrity: {} });
  refused("wrong_app", {});
});

test("a Play purchase token is Premium while Google says the subscription is live", async () => {
  const account = serviceAccount({ GOOGLE_SERVICE_ACCOUNT_JSON: googleAccount() });
  const token = "purchase-token-".padEnd(60, "a");
  const ask = (subscription) => playSubscription({ token, packageName: BUNDLE, products: ["premium"], account, fetch: fakeGoogle({ subscription }).send, now: NOW });
  const expiry = new Date(NOW + 86_400_000).toISOString();
  const live = await ask({ subscriptionState: "SUBSCRIPTION_STATE_ACTIVE", lineItems: [{ productId: "premium", expiryTime: expiry }] });
  assert.deepEqual(live, { expires: NOW + 86_400_000, productId: "premium" });
  // Cancelled, but paid until tomorrow.
  await ask({ subscriptionState: "SUBSCRIPTION_STATE_CANCELED", lineItems: [{ productId: "premium", expiryTime: expiry }] });
  await failsWith("expired", () => ask({ subscriptionState: "SUBSCRIPTION_STATE_EXPIRED", lineItems: [{ productId: "premium", expiryTime: expiry }] }));
  await failsWith("expired", () => ask({ subscriptionState: "SUBSCRIPTION_STATE_ACTIVE", lineItems: [{ productId: "premium", expiryTime: new Date(NOW - 1).toISOString() }] }));
  await failsWith("expired", () => ask({ subscriptionState: "SUBSCRIPTION_STATE_ACTIVE", lineItems: [{ productId: "coins", expiryTime: expiry }] }));
  await failsWith("bad_purchase", () => ask(new Response("{}", { status: 404 })));
  await failsWith("google_failed", () => ask(new Response("{}", { status: 500 })));
  await failsWith("bad_purchase", () => playSubscription({ token: "short", packageName: BUNDLE, products: ["premium"], account, now: NOW }));
});
