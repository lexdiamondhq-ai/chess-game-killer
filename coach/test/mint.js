// For the tests only: makes what Apple would make (a root, an intermediate, an
// App Attest key with its attestation and assertions, a signed App Store
// transaction) with throwaway keys, so the checks in src/appcheck.js run
// against real signatures without Apple. Nothing here is used by the server.

import crypto from "node:crypto";

// --- DER, written -------------------------------------------------------------

function der(tag, ...parts) {
  const content = Buffer.concat(parts);
  let length;
  if (content.length < 0x80) length = Buffer.from([content.length]);
  else if (content.length < 0x100) length = Buffer.from([0x81, content.length]);
  else length = Buffer.from([0x82, content.length >> 8, content.length & 0xff]);
  return Buffer.concat([Buffer.from([tag]), length, content]);
}

const seq = (...parts) => der(0x30, ...parts);

function oid(text) {
  const [first, second, ...rest] = text.split(".").map(Number);
  const bytes = [first * 40 + second];
  for (let value of rest) {
    const group = [value & 0x7f];
    while ((value = Math.floor(value / 128)) > 0) group.unshift((value & 0x7f) | 0x80);
    bytes.push(...group);
  }
  return der(0x06, Buffer.from(bytes));
}

function name(common) {
  return seq(der(0x31, seq(oid("2.5.4.3"), der(0x0c, Buffer.from(common)))));
}

function time(ms) {
  const text = new Date(ms).toISOString().replace(/[-:T]/g, "").slice(2, 14) + "Z";
  return der(0x17, Buffer.from(text));
}

function extension(id, value) {
  return seq(oid(id), der(0x04, value));
}

const ECDSA = { sha256: "1.2.840.10045.4.3.2", sha384: "1.2.840.10045.4.3.3" };
const YEAR = 365 * 24 * 60 * 60 * 1000;

/** A certificate for `subject`'s public key, signed by `issuer` ({ name, privateKey, hash }). */
export function certificate({ subject, publicKey, issuer, ca = false, extensions = [], notBefore, notAfter }) {
  const all = [...extensions];
  if (ca) all.push(extension("2.5.29.19", seq(der(0x01, Buffer.from([0xff])))));
  const algorithm = seq(oid(ECDSA[issuer.hash]));
  const tbs = seq(
    der(0xa0, der(0x02, Buffer.from([2]))),
    der(0x02, crypto.randomBytes(8).map((byte, index) => (index === 0 ? byte & 0x7f : byte))),
    algorithm,
    name(issuer.name),
    seq(time(notBefore), time(notAfter)),
    name(subject),
    publicKey.export({ type: "spki", format: "der" }),
    der(0xa3, seq(...all)),
  );
  const signature = crypto.sign(issuer.hash, tbs, issuer.privateKey);
  return new Uint8Array(seq(tbs, algorithm, der(0x03, Buffer.from([0]), signature)));
}

/** A root and an intermediate under it, as Apple's are: P-384 keys, valid around `now`. */
export function authority(now, { rootName = "Test Root CA", intermediateExtensions = [] } = {}) {
  const rootKeys = crypto.generateKeyPairSync("ec", { namedCurve: "P-384" });
  const middleKeys = crypto.generateKeyPairSync("ec", { namedCurve: "P-384" });
  const rootSigner = { name: rootName, privateKey: rootKeys.privateKey, hash: "sha384" };
  const dates = { notBefore: now - YEAR, notAfter: now + YEAR };
  const root = certificate({ subject: rootName, publicKey: rootKeys.publicKey, issuer: rootSigner, ca: true, ...dates });
  const intermediate = certificate({
    subject: "Test Intermediate CA",
    publicKey: middleKeys.publicKey,
    issuer: rootSigner,
    ca: true,
    extensions: intermediateExtensions,
    ...dates,
  });
  return { root, intermediate, signer: { name: "Test Intermediate CA", privateKey: middleKeys.privateKey, hash: "sha256" }, dates };
}

// --- CBOR, written ------------------------------------------------------------

function cborHead(major, count) {
  if (count < 24) return Buffer.from([(major << 5) | count]);
  if (count < 0x100) return Buffer.from([(major << 5) | 24, count]);
  return Buffer.from([(major << 5) | 25, count >> 8, count & 0xff]);
}

export function cbor(value) {
  if (typeof value === "string") return Buffer.concat([cborHead(3, Buffer.byteLength(value)), Buffer.from(value)]);
  if (value instanceof Uint8Array) return Buffer.concat([cborHead(2, value.length), value]);
  if (Array.isArray(value)) return Buffer.concat([cborHead(4, value.length), ...value.map(cbor)]);
  const keys = Object.keys(value);
  return Buffer.concat([cborHead(5, keys.length), ...keys.flatMap((key) => [cbor(key), cbor(value[key])])]);
}

// --- App Attest ---------------------------------------------------------------

const sha256 = (bytes) => crypto.createHash("sha256").update(bytes).digest();

function counterBytes(counter) {
  const bytes = Buffer.alloc(4);
  bytes.writeUInt32BE(counter);
  return bytes;
}

/**
 * An iPhone with an App Attest key, under the test authority `ca`. `attest(challenge)`
 * gives { keyId, attestation } as DCAppAttestService would; `assert(clientData)`
 * signs a request, counting up as the Secure Enclave does.
 */
export function phone(ca, { appId = "TEAM123456.com.chessgamekiller.app", development = false } = {}) {
  const keys = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  // The public key as an uncompressed point: the last 65 bytes of its SPKI.
  const point = keys.publicKey.export({ type: "spki", format: "der" }).subarray(-65);
  const id = sha256(point);
  const rpIdHash = sha256(Buffer.from(appId));
  let counter = 0;
  return {
    keyId: id.toString("base64"),
    attest(challenge, { count = 0, signedCount = count } = {}) {
      const aaguid = development ? Buffer.from("appattestdevelop") : Buffer.concat([Buffer.from("appattest"), Buffer.alloc(7)]);
      const authData = Buffer.concat([
        rpIdHash,
        Buffer.from([0x40]),
        counterBytes(signedCount),
        aaguid,
        Buffer.from([0, id.length]),
        id,
        Buffer.from("cose-key-goes-here"),
      ]);
      const nonce = sha256(Buffer.concat([authData, sha256(Buffer.from(challenge))]));
      const leaf = certificate({
        subject: "attested key",
        publicKey: keys.publicKey,
        issuer: ca.signer,
        extensions: [extension("1.2.840.113635.100.8.2", seq(der(0xa1, der(0x04, nonce))))],
        ...ca.dates,
      });
      const attestation = cbor({
        fmt: "apple-appattest",
        attStmt: { x5c: [leaf, ca.intermediate], receipt: new Uint8Array([1, 2, 3]) },
        authData: new Uint8Array(authData),
      });
      return { keyId: id.toString("base64"), attestation: new Uint8Array(attestation) };
    },
    /** One assertion over `clientData` (text). `at` forces a counter, to replay an old one. */
    assert(clientData, { at } = {}) {
      const count = at ?? (counter += 1);
      const authData = Buffer.concat([rpIdHash, Buffer.from([0x01]), counterBytes(count)]);
      const nonce = sha256(Buffer.concat([authData, sha256(Buffer.from(clientData))]));
      const signature = crypto.sign("sha256", nonce, keys.privateKey);
      return new Uint8Array(cbor({ signature: new Uint8Array(signature), authenticatorData: new Uint8Array(authData) }));
    },
  };
}

// --- The App Store's signed transaction ----------------------------------------

/** An App Store authority: its intermediate and leaf carry Apple's marks. */
export function appStore(now) {
  const ca = authority(now, { intermediateExtensions: [extension("1.2.840.113635.100.6.2.1", der(0x05))] });
  const keys = crypto.generateKeyPairSync("ec", { namedCurve: "prime256v1" });
  const leaf = certificate({
    subject: "store signing",
    publicKey: keys.publicKey,
    issuer: ca.signer,
    extensions: [extension("1.2.840.113635.100.6.11.1", der(0x05))],
    ...ca.dates,
  });
  const b64url = (bytes) => Buffer.from(bytes).toString("base64url");
  return {
    root: ca.root,
    /** A transaction as `Transaction.jwsRepresentation` gives it. `signWith` swaps the signing key, to forge one. */
    transaction(payload, { signWith = keys.privateKey } = {}) {
      const header = { alg: "ES256", x5c: [leaf, ca.intermediate, ca.root].map((bytes) => Buffer.from(bytes).toString("base64")) };
      const unsigned = `${b64url(JSON.stringify(header))}.${b64url(JSON.stringify(payload))}`;
      const signature = crypto.sign("sha256", Buffer.from(unsigned), { key: signWith, dsaEncoding: "ieee-p1363" });
      return `${unsigned}.${b64url(signature)}`;
    },
  };
}

/** A Google service account with a throwaway key, as the GOOGLE_SERVICE_ACCOUNT_JSON secret holds it. */
export function googleAccount() {
  const { privateKey } = crypto.generateKeyPairSync("rsa", { modulusLength: 2048 });
  return JSON.stringify({
    client_email: "tests@example.iam.gserviceaccount.com",
    private_key: privateKey.export({ type: "pkcs8", format: "pem" }),
  });
}
