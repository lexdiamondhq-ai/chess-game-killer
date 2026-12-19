// Proofs that a request comes from the real app, checked with Web Crypto only
// (no libraries), so it runs the same on Cloudflare Workers and in Node's tests:
//
// - iPhone: Apple's App Attest. verifyAttestation checks a new key's certificate
//   chain up to Apple's App Attest root; verifyAssertion checks each request's
//   signature and its counter with the key that was kept.
// - iPhone Premium: verifyTransaction checks the App Store's signed transaction
//   (StoreKit 2, a JWS) up to Apple Root CA - G3.
// - Android: Play Integrity tokens and Play subscriptions are checked by asking
//   Google with a service account (decodeIntegrity, playSubscription).
//
// The same file lives in coach/src and scanner/src (each server is deployed on
// its own); scanner/test checks the two copies are identical. Change both.
//
// Every failure throws CheckFailure with a short code. Nothing here logs.

const ENCODER = new TextEncoder();
const DECODER = new TextDecoder();

/** Why a proof was turned down: a short code such as "bad_chain" or "replayed". */
export class CheckFailure extends Error {
  constructor(code) {
    super(code);
    this.name = "CheckFailure";
    this.code = code;
  }
}

function fail(code) {
  throw new CheckFailure(code);
}

// ---------------------------------------------------------------------------
// Apple's public root certificates (DER, base64). Both are self-signed, and both
// were checked against their own signatures when they were added (2026-12-18).
// SHA-256 fingerprints, to compare with apple.com/certificateauthority:
//   App Attestation Root CA: 1C:B9:82:3B:A2:8B:A6:AD:2D:33:A0:06:94:1D:E2:AE:4F:51:3E:F1:D4:E8:31:B9:F7:E0:FA:7B:62:42:C9:32
//   Apple Root CA - G3:      63:34:3A:BF:B8:9A:6A:03:EB:B5:7E:9B:3F:5F:A7:BE:7C:4F:5C:75:6F:30:17:B3:A8:C4:88:C3:65:3E:91:79

const APPLE_APP_ATTEST_ROOT =
  "MIICITCCAaegAwIBAgIQC/O+DvHN0uD7jG5yH2IXmDAKBggqhkjOPQQDAzBSMSYw" +
  "JAYDVQQDDB1BcHBsZSBBcHAgQXR0ZXN0YXRpb24gUm9vdCBDQTETMBEGA1UECgwK" +
  "QXBwbGUgSW5jLjETMBEGA1UECAwKQ2FsaWZvcm5pYTAeFw0yMDAzMTgxODMyNTNa" +
  "Fw00NTAzMTUwMDAwMDBaMFIxJjAkBgNVBAMMHUFwcGxlIEFwcCBBdHRlc3RhdGlv" +
  "biBSb290IENBMRMwEQYDVQQKDApBcHBsZSBJbmMuMRMwEQYDVQQIDApDYWxpZm9y" +
  "bmlhMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAERTHhmLW07ATaFQIEVwTtT4dyctdh" +
  "NbJhFs/Ii2FdCgAHGbpphY3+d8qjuDngIN3WVhQUBHAoMeQ/cLiP1sOUtgjqK9au" +
  "Yen1mMEvRq9Sk3Jm5X8U62H+xTD3FE9TgS41o0IwQDAPBgNVHRMBAf8EBTADAQH/" +
  "MB0GA1UdDgQWBBSskRBTM72+aEH/pwyp5frq5eWKoTAOBgNVHQ8BAf8EBAMCAQYw" +
  "CgYIKoZIzj0EAwMDaAAwZQIwQgFGnByvsiVbpTKwSga0kP0e8EeDS4+sQmTvb7vn" +
  "53O5+FRXgeLhpJ06ysC5PrOyAjEAp5U4xDgEgllF7En3VcE3iexZZtKeYnpqtijV" +
  "oyFraWVIyd/dganmrduC1bmTBGwD";

const APPLE_ROOT_G3 =
  "MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwS" +
  "QXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9u" +
  "IEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcN" +
  "MTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBS" +
  "b290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9y" +
  "aXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49" +
  "AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtf" +
  "TjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517" +
  "IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySr" +
  "MA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gA" +
  "MGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4" +
  "at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM" +
  "6BgD56KyKA==";

/** Apple's App Attest root, as DER bytes. A function: workers may only export functions and classes. */
export function appAttestRoot() {
  return b64decode(APPLE_APP_ATTEST_ROOT);
}

/** Apple Root CA - G3 (the App Store's signatures), as DER bytes. */
export function appStoreRoot() {
  return b64decode(APPLE_ROOT_G3);
}

// ---------------------------------------------------------------------------
// Bytes

/** Base64 or base64url text as bytes; null when it isn't base64. */
export function b64decode(text) {
  if (typeof text !== "string") return null;
  const plain = text.trim().replace(/-/g, "+").replace(/_/g, "/").replace(/=+$/, "");
  if (plain === "" || /[^A-Za-z0-9+/]/.test(plain) || plain.length % 4 === 1) return null;
  try {
    const binary = atob(plain + "=".repeat((4 - (plain.length % 4)) % 4));
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
    return bytes;
  } catch {
    return null;
  }
}

export function b64encode(bytes) {
  let binary = "";
  for (let i = 0; i < bytes.length; i += 0x8000) {
    binary += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
  }
  return btoa(binary);
}

export function b64url(bytes) {
  return b64encode(bytes).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function hex(bytes) {
  return Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
}

export function utf8(text) {
  return ENCODER.encode(text);
}

export function concat(...parts) {
  const out = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let at = 0;
  for (const part of parts) {
    out.set(part, at);
    at += part.length;
  }
  return out;
}

export async function sha256(bytes) {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
}

/** Compares without stopping at the first difference. */
export function sameBytes(a, b) {
  if (!a || !b || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i += 1) diff |= a[i] ^ b[i];
  return diff === 0;
}

// ---------------------------------------------------------------------------
// DER (the encoding of certificates), read only as far as these checks need

const OID_ECDSA_SHA256 = "1.2.840.10045.4.3.2";
const OID_ECDSA_SHA384 = "1.2.840.10045.4.3.3";
const OID_ECDSA_SHA512 = "1.2.840.10045.4.3.4";
const OID_P256 = "1.2.840.10045.3.1.7";
const OID_P384 = "1.3.132.0.34";
const OID_BASIC_CONSTRAINTS = "2.5.29.19";
/** The App Attest nonce inside the key's certificate. */
const OID_ATTEST_NONCE = "1.2.840.113635.100.8.2";
/** Marks the App Store's signing certificate, and Apple's intermediate above it. */
const OID_STORE_LEAF = "1.2.840.113635.100.6.11.1";
const OID_STORE_INTERMEDIATE = "1.2.840.113635.100.6.2.1";

const CURVES = {
  [OID_P256]: { name: "P-256", size: 32 },
  [OID_P384]: { name: "P-384", size: 48 },
};
const HASHES = {
  [OID_ECDSA_SHA256]: "SHA-256",
  [OID_ECDSA_SHA384]: "SHA-384",
  [OID_ECDSA_SHA512]: "SHA-512",
};

/** One DER element at `offset`: its tag, where its content starts and where it ends. */
function derAt(bytes, offset, limit = bytes.length) {
  if (offset + 2 > limit) fail("bad_der");
  const tag = bytes[offset];
  let length = bytes[offset + 1];
  let contentStart = offset + 2;
  if (length & 0x80) {
    const count = length & 0x7f;
    if (count === 0 || count > 4 || contentStart + count > limit) fail("bad_der");
    length = 0;
    for (let i = 0; i < count; i += 1) length = length * 256 + bytes[contentStart + i];
    contentStart += count;
  }
  const end = contentStart + length;
  if (end > limit) fail("bad_der");
  return { tag, start: offset, contentStart, end };
}

/** The elements inside a constructed element (a SEQUENCE, a SET, an explicit tag). */
function derChildren(bytes, node) {
  const children = [];
  let at = node.contentStart;
  while (at < node.end) {
    const child = derAt(bytes, at, node.end);
    children.push(child);
    at = child.end;
  }
  return children;
}

function derContent(bytes, node) {
  return bytes.subarray(node.contentStart, node.end);
}

/** An OBJECT IDENTIFIER's content as dotted numbers. */
function oidText(content) {
  if (content.length === 0) return "";
  const parts = [Math.floor(content[0] / 40), content[0] % 40];
  let value = 0;
  for (let i = 1; i < content.length; i += 1) {
    value = value * 128 + (content[i] & 0x7f);
    if (!(content[i] & 0x80)) {
      parts.push(value);
      value = 0;
    }
  }
  return parts.join(".");
}

/** UTCTime (YYMMDDHHMMSSZ) or GeneralizedTime (YYYYMMDDHHMMSSZ) as milliseconds. */
function derTime(bytes, node) {
  const text = DECODER.decode(derContent(bytes, node));
  const match = node.tag === 0x17 ? /^(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)Z$/.exec(text) : /^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)Z$/.exec(text);
  if (!match) fail("bad_der");
  let year = Number(match[1]);
  if (node.tag === 0x17) year += year < 50 ? 2000 : 1900;
  return Date.UTC(year, Number(match[2]) - 1, Number(match[3]), Number(match[4]), Number(match[5]), Number(match[6]));
}

/**
 * The parts of an X.509 certificate these checks use. Only elliptic-curve keys
 * (P-256, P-384) are understood, which is all Apple uses here.
 */
export function parseCertificate(der) {
  const certificate = derAt(der, 0);
  if (certificate.tag !== 0x30) fail("bad_der");
  const [tbs, algorithm, signature] = derChildren(der, certificate);
  if (!tbs || !algorithm || !signature || tbs.tag !== 0x30 || signature.tag !== 0x03) fail("bad_der");
  const fields = derChildren(der, tbs);
  const first = fields[0] && fields[0].tag === 0xa0 ? 1 : 0;
  const [, , issuer, validity, subject, spki] = fields.slice(first);
  if (!issuer || !validity || !subject || !spki) fail("bad_der");
  const [notBefore, notAfter] = derChildren(der, validity);
  const [keyAlgorithm, keyBits] = derChildren(der, spki);
  if (!notBefore || !notAfter || !keyAlgorithm || !keyBits || keyBits.tag !== 0x03) fail("bad_der");
  const keyOids = derChildren(der, keyAlgorithm).map((node) => oidText(derContent(der, node)));

  const extensions = new Map();
  const block = fields.find((node) => node.tag === 0xa3);
  if (block) {
    const list = derChildren(der, block)[0];
    for (const extension of list ? derChildren(der, list) : []) {
      const parts = derChildren(der, extension);
      const value = parts[parts.length - 1];
      if (parts.length < 2 || parts[0].tag !== 0x06 || value.tag !== 0x04) continue;
      extensions.set(oidText(derContent(der, parts[0])), derContent(der, value));
    }
  }
  let isCA = false;
  const basic = extensions.get(OID_BASIC_CONSTRAINTS);
  if (basic) {
    const sequence = derAt(basic, 0);
    const flag = derChildren(basic, sequence)[0];
    isCA = Boolean(flag && flag.tag === 0x01 && basic[flag.contentStart] !== 0);
  }
  return {
    tbs: der.subarray(tbs.start, tbs.end),
    signatureAlgorithm: oidText(derContent(der, derChildren(der, algorithm)[0])),
    // A BIT STRING starts with a count of unused bits (always 0 here).
    signature: der.subarray(signature.contentStart + 1, signature.end),
    issuer: der.subarray(issuer.start, issuer.end),
    subject: der.subarray(subject.start, subject.end),
    notBefore: derTime(der, notBefore),
    notAfter: derTime(der, notAfter),
    spki: der.subarray(spki.start, spki.end),
    curve: keyOids[1] || "",
    publicKey: der.subarray(keyBits.contentStart + 1, keyBits.end),
    extensions,
    isCA,
  };
}

/** An ECDSA signature as DER (two INTEGERs) turned into the r||s form Web Crypto takes. */
export function rawSignature(der, size) {
  const sequence = derAt(der, 0);
  const numbers = sequence.tag === 0x30 ? derChildren(der, sequence) : [];
  if (numbers.length !== 2 || numbers.some((node) => node.tag !== 0x02)) fail("bad_signature");
  const out = new Uint8Array(size * 2);
  numbers.forEach((node, index) => {
    let value = derContent(der, node);
    while (value.length > size && value[0] === 0) value = value.subarray(1);
    if (value.length > size) fail("bad_signature");
    out.set(value, size * (index + 1) - value.length);
  });
  return out;
}

async function importKey(spki, curveOid) {
  const curve = CURVES[curveOid];
  if (!curve) fail("bad_key");
  try {
    const key = await crypto.subtle.importKey("spki", spki, { name: "ECDSA", namedCurve: curve.name }, false, ["verify"]);
    return { key, size: curve.size };
  } catch {
    return fail("bad_key");
  }
}

/** True when `parent`'s key signed `child`. */
async function signedBy(child, parent) {
  const hash = HASHES[child.signatureAlgorithm];
  if (!hash) return false;
  const { key, size } = await importKey(parent.spki, parent.curve);
  let signature;
  try {
    signature = rawSignature(child.signature, size);
  } catch {
    return false;
  }
  return crypto.subtle.verify({ name: "ECDSA", hash }, key, signature, child.tbs);
}

/**
 * Checks a chain of two certificates (the leaf, then the intermediate that
 * signed it) up to `root`, our own copy of Apple's root: each is signed by the
 * next, each is within its dates at `at`, and the intermediate may sign
 * certificates. A root sent along in the chain is ignored. Returns the two,
 * parsed.
 */
export async function verifyChain(chain, root, at) {
  if (!Array.isArray(chain) || chain.length < 2 || !chain[0] || !chain[1]) fail("bad_chain");
  let leaf;
  let intermediate;
  let anchor;
  try {
    leaf = parseCertificate(chain[0]);
    intermediate = parseCertificate(chain[1]);
    anchor = parseCertificate(root);
  } catch {
    fail("bad_chain");
  }
  for (const certificate of [leaf, intermediate, anchor]) {
    if (at < certificate.notBefore || at > certificate.notAfter) fail("expired_chain");
  }
  if (!intermediate.isCA || leaf.isCA) fail("bad_chain");
  if (!sameBytes(leaf.issuer, intermediate.subject) || !sameBytes(intermediate.issuer, anchor.subject)) fail("bad_chain");
  if (!(await signedBy(leaf, intermediate)) || !(await signedBy(intermediate, anchor))) fail("bad_chain");
  return { leaf, intermediate };
}

// ---------------------------------------------------------------------------
// CBOR (the encoding of App Attest's objects), read only

/** Decodes one CBOR value: numbers, byte strings, text, lists, maps, true/false/null. */
export function cborDecode(bytes) {
  const state = { at: 0, depth: 0 };
  const value = cborValue(bytes, state);
  if (state.at !== bytes.length) fail("bad_cbor");
  return value;
}

function cborValue(bytes, state) {
  if (state.at >= bytes.length || state.depth > 8) fail("bad_cbor");
  const first = bytes[state.at];
  state.at += 1;
  const major = first >> 5;
  const info = first & 0x1f;
  if (major === 7) {
    if (info === 20) return false;
    if (info === 21) return true;
    if (info === 22 || info === 23) return null;
    return fail("bad_cbor");
  }
  let count = info;
  if (info >= 24) {
    const width = info === 24 ? 1 : info === 25 ? 2 : info === 26 ? 4 : 0;
    if (width === 0 || state.at + width > bytes.length) fail("bad_cbor");
    count = 0;
    for (let i = 0; i < width; i += 1) count = count * 256 + bytes[state.at + i];
    state.at += width;
  }
  if (major === 0) return count;
  if (major === 1) return -1 - count;
  if (major === 2 || major === 3) {
    if (state.at + count > bytes.length) fail("bad_cbor");
    const slice = bytes.subarray(state.at, state.at + count);
    state.at += count;
    return major === 2 ? slice : DECODER.decode(slice);
  }
  if (count > 64) fail("bad_cbor");
  state.depth += 1;
  let value;
  if (major === 4) {
    value = [];
    for (let i = 0; i < count; i += 1) value.push(cborValue(bytes, state));
  } else if (major === 5) {
    value = {};
    for (let i = 0; i < count; i += 1) {
      const key = cborValue(bytes, state);
      value[String(key)] = cborValue(bytes, state);
    }
  } else {
    fail("bad_cbor");
  }
  state.depth -= 1;
  return value;
}

// ---------------------------------------------------------------------------
// iPhone: App Attest

const AAGUID_PRODUCTION = concat(utf8("appattest"), new Uint8Array(7));
const AAGUID_DEVELOPMENT = utf8("appattestdevelop");

/** True when the authenticator data's first 32 bytes are the hash of one of our app IDs. */
async function forOurApp(authData, appIds) {
  for (const appId of appIds) {
    if (sameBytes(authData.subarray(0, 32), await sha256(utf8(appId)))) return true;
  }
  return false;
}

function counterOf(authData) {
  return ((authData[33] << 24) | (authData[34] << 16) | (authData[35] << 8) | authData[36]) >>> 0;
}

/**
 * Checks a new key's attestation, following Apple's steps ("Validating apps
 * that connect to your server"). `attestation` is what DCAppAttestService
 * returned; `clientData` the bytes whose SHA-256 the app passed to it (our
 * challenge); `keyId` the key's id (base64); `appIds` our app IDs
 * ("TEAMID.bundle.id"). Returns the key to keep: { publicKey (SPKI, base64),
 * environment }.
 */
export async function verifyAttestation({ attestation, clientData, keyId, appIds, root = appAttestRoot(), now = Date.now() }) {
  let object;
  try {
    object = cborDecode(attestation);
  } catch {
    fail("bad_attestation");
  }
  const statement = object && object.attStmt;
  const authData = object && object.authData;
  if (!object || object.fmt !== "apple-appattest" || !statement || !Array.isArray(statement.x5c) || !(authData instanceof Uint8Array)) {
    fail("bad_attestation");
  }
  if (statement.x5c.some((certificate) => !(certificate instanceof Uint8Array)) || authData.length < 55) fail("bad_attestation");
  // 1. The certificates lead up to Apple's App Attest root.
  const { leaf } = await verifyChain(statement.x5c, root, now);
  // 2-4. The certificate carries a nonce made from this attestation and our challenge.
  const nonce = await sha256(concat(authData, await sha256(clientData)));
  const extension = leaf.extensions.get(OID_ATTEST_NONCE);
  if (!extension) fail("bad_nonce");
  let carried;
  try {
    const tagged = derChildren(extension, derAt(extension, 0))[0];
    carried = derContent(extension, derChildren(extension, tagged)[0]);
  } catch {
    fail("bad_nonce");
  }
  if (!sameBytes(carried, nonce)) fail("bad_nonce");
  // 5. The key's id is the hash of the certificate's public key.
  const id = b64decode(keyId);
  if (!id || !sameBytes(id, await sha256(leaf.publicKey))) fail("bad_key");
  // 6. Made for our app.
  if (!(await forOurApp(authData, appIds))) fail("wrong_app");
  // 7. A new key has signed nothing yet.
  if (counterOf(authData) !== 0) fail("bad_counter");
  // 8. Apple's App Attest made it: the App Store's kind, or a development build's.
  const aaguid = authData.subarray(37, 53);
  const environment = sameBytes(aaguid, AAGUID_PRODUCTION) ? "production" : sameBytes(aaguid, AAGUID_DEVELOPMENT) ? "development" : null;
  if (!environment) fail("bad_attestation");
  // 9. The credential is this key.
  const length = (authData[53] << 8) | authData[54];
  if (!sameBytes(authData.subarray(55, 55 + length), id)) fail("bad_key");
  return { publicKey: b64encode(leaf.spki), environment };
}

/**
 * Checks one request's assertion. `assertion` is what generateAssertion
 * returned; `clientData` the bytes whose SHA-256 the app passed to it;
 * `publicKey` the key kept at attestation; `counter` the last count seen for
 * it. Returns the new count to keep. A count that didn't go up is a replay.
 */
export async function verifyAssertion({ assertion, clientData, publicKey, appIds, counter }) {
  let object;
  try {
    object = cborDecode(assertion);
  } catch {
    fail("bad_assertion");
  }
  const signature = object && object.signature;
  const authData = object && object.authenticatorData;
  if (!(signature instanceof Uint8Array) || !(authData instanceof Uint8Array) || authData.length < 37) fail("bad_assertion");
  const nonce = await sha256(concat(authData, await sha256(clientData)));
  const spki = b64decode(publicKey);
  if (!spki) fail("bad_key");
  const { key, size } = await importKey(spki, OID_P256);
  let raw;
  try {
    raw = rawSignature(signature, size);
  } catch {
    fail("bad_signature");
  }
  if (!(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, raw, nonce))) fail("bad_signature");
  if (!(await forOurApp(authData, appIds))) fail("wrong_app");
  const count = counterOf(authData);
  if (count <= (Number(counter) || 0)) fail("replayed");
  return { counter: count };
}

// ---------------------------------------------------------------------------
// iPhone Premium: the App Store's signed transaction (StoreKit 2)

/**
 * Checks a StoreKit 2 transaction (`Transaction.jwsRepresentation`): signed by
 * the App Store (certificates up to Apple Root CA - G3), for our app, for one
 * of our Premium products, not refunded and not run out. Returns
 * { expires (ms), productId, environment }.
 */
export async function verifyTransaction({ jws, bundleId, products, root = appStoreRoot(), now = Date.now() }) {
  const parts = typeof jws === "string" ? jws.trim().split(".") : [];
  if (parts.length !== 3) fail("bad_transaction");
  let header;
  let payload;
  try {
    header = JSON.parse(DECODER.decode(b64decode(parts[0])));
    payload = JSON.parse(DECODER.decode(b64decode(parts[1])));
  } catch {
    fail("bad_transaction");
  }
  const signature = b64decode(parts[2]);
  if (!header || header.alg !== "ES256" || !Array.isArray(header.x5c) || !signature || signature.length !== 64 || !payload) {
    fail("bad_transaction");
  }
  const chain = header.x5c.map((certificate) => b64decode(certificate));
  // The certificates are judged as of the day Apple signed, so a year-long plan
  // doesn't stop being Premium when Apple's signing certificate is renewed.
  const signedAt = Number.isFinite(payload.signedDate) && payload.signedDate > 0 && payload.signedDate <= now ? payload.signedDate : now;
  const { leaf, intermediate } = await verifyChain(chain, root, signedAt);
  if (!leaf.extensions.has(OID_STORE_LEAF) || !intermediate.extensions.has(OID_STORE_INTERMEDIATE)) fail("bad_chain");
  const { key } = await importKey(leaf.spki, leaf.curve);
  const signed = utf8(`${parts[0]}.${parts[1]}`);
  if (!(await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, signature, signed))) fail("bad_signature");

  if (payload.bundleId !== bundleId) fail("wrong_app");
  if (!products.includes(payload.productId)) fail("wrong_product");
  if (payload.revocationDate) fail("revoked");
  const expires = Number(payload.expiresDate);
  if (!Number.isFinite(expires) || expires <= now) fail("expired");
  return { expires, productId: payload.productId, environment: String(payload.environment || "") };
}

// ---------------------------------------------------------------------------
// Android: Google's APIs, asked with a service account

const GOOGLE_SCOPES = "https://www.googleapis.com/auth/playintegrity https://www.googleapis.com/auth/androidpublisher";
/** Google's sign-in tokens last an hour; kept in memory while this worker is awake. */
const googleTokens = new Map();

/** The service account from the GOOGLE_SERVICE_ACCOUNT_JSON secret, or null when it isn't set or isn't one. */
export function serviceAccount(env) {
  try {
    const account = JSON.parse(String(env.GOOGLE_SERVICE_ACCOUNT_JSON || ""));
    if (typeof account.client_email === "string" && typeof account.private_key === "string") return account;
  } catch {
    // Not set, or not JSON.
  }
  return null;
}

/** A Google access token for the service account (signed in with its private key). */
export async function googleAccessToken(account, { fetch: send = fetch, now = Date.now() } = {}) {
  const kept = googleTokens.get(account.client_email);
  if (kept && kept.until > now + 60_000) return kept.token;
  const pem = account.private_key.replace(/-----[A-Z ]+-----/g, "").replace(/\s+/g, "");
  const der = b64decode(pem);
  if (!der) fail("google_key");
  let key;
  try {
    key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  } catch {
    fail("google_key");
  }
  const seconds = Math.floor(now / 1000);
  const claims = { iss: account.client_email, scope: GOOGLE_SCOPES, aud: "https://oauth2.googleapis.com/token", iat: seconds, exp: seconds + 3600 };
  const unsigned = `${b64url(utf8(JSON.stringify({ alg: "RS256", typ: "JWT" })))}.${b64url(utf8(JSON.stringify(claims)))}`;
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, utf8(unsigned)));
  const answer = await send("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: `grant_type=${encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer")}&assertion=${unsigned}.${b64url(signature)}`,
  });
  if (!answer.ok) fail("google_auth");
  const body = await answer.json();
  if (!body || typeof body.access_token !== "string") fail("google_auth");
  googleTokens.set(account.client_email, { token: body.access_token, until: now + (Number(body.expires_in) || 3600) * 1000 });
  return body.access_token;
}

/** Asks Google to open a Play Integrity token. Returns Google's verdict (tokenPayloadExternal). */
export async function decodeIntegrity({ token, packageName, account, fetch: send = fetch, now = Date.now() }) {
  const access = await googleAccessToken(account, { fetch: send, now });
  const answer = await send(`https://playintegrity.googleapis.com/v1/${encodeURIComponent(packageName)}:decodeIntegrityToken`, {
    method: "POST",
    headers: { authorization: `Bearer ${access}`, "content-type": "application/json" },
    body: JSON.stringify({ integrity_token: token }),
  });
  if (!answer.ok) fail(answer.status === 400 ? "bad_integrity" : "google_failed");
  const body = await answer.json();
  if (!body || typeof body.tokenPayloadExternal !== "object" || body.tokenPayloadExternal === null) fail("bad_integrity");
  return body.tokenPayloadExternal;
}

/** How old a Play Integrity verdict may be. */
const INTEGRITY_MAX_AGE_MS = 10 * 60 * 1000;

/**
 * Judges Google's verdict: made for our app and for this request (`requestHash`),
 * fresh, the app is the one Google Play knows, and the phone is a real Android
 * phone. Throws CheckFailure otherwise.
 */
export function checkIntegrity(verdict, { packageName, requestHash, now = Date.now() }) {
  const request = verdict.requestDetails || {};
  if (request.requestPackageName !== packageName) fail("wrong_app");
  if ((request.requestHash ?? request.nonce) !== requestHash) fail("bad_nonce");
  const made = Number(request.timestampMillis);
  if (!Number.isFinite(made) || Math.abs(now - made) > INTEGRITY_MAX_AGE_MS) fail("stale");
  if ((verdict.appIntegrity || {}).appRecognitionVerdict !== "PLAY_RECOGNIZED") fail("unknown_app");
  const device = (verdict.deviceIntegrity || {}).deviceRecognitionVerdict;
  if (!Array.isArray(device) || !device.includes("MEETS_DEVICE_INTEGRITY")) fail("bad_device");
}

const PLAY_ACTIVE = new Set(["SUBSCRIPTION_STATE_ACTIVE", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD", "SUBSCRIPTION_STATE_CANCELED"]);

/**
 * Asks Google Play whether a purchase token is a live Premium subscription
 * (a cancelled one counts until the time already paid for runs out).
 * Returns { expires (ms), productId }.
 */
export async function playSubscription({ token, packageName, products, account, fetch: send = fetch, now = Date.now() }) {
  if (typeof token !== "string" || !/^[A-Za-z0-9._-]{20,1000}$/.test(token)) fail("bad_purchase");
  const access = await googleAccessToken(account, { fetch: send, now });
  const answer = await send(
    `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(packageName)}/purchases/subscriptionsv2/tokens/${encodeURIComponent(token)}`,
    { headers: { authorization: `Bearer ${access}` } },
  );
  if (answer.status === 400 || answer.status === 404 || answer.status === 410) fail("bad_purchase");
  if (!answer.ok) fail("google_failed");
  const body = await answer.json();
  if (!body || !PLAY_ACTIVE.has(body.subscriptionState)) fail("expired");
  let best = null;
  for (const item of Array.isArray(body.lineItems) ? body.lineItems : []) {
    const expires = Date.parse(item && item.expiryTime);
    if (!item || !products.includes(item.productId) || !Number.isFinite(expires) || expires <= now) continue;
    if (!best || expires > best.expires) best = { expires, productId: item.productId };
  }
  return best || fail("expired");
}
