// Block, report and "delete my account": what the Directory (directory.js)
// keeps for them, as plain functions over its SQLite storage so they can be
// tested without Cloudflare (test/safety.test.js).
//
// `sql` is the Durable Object's storage.sql: sql.exec(query, ...values) with
// .toArray() and .one() on what comes back. Players are known only by the
// SHA-256 of their app's player key, as everywhere on this server.

/** A report is kept this long for the owner to read, then deleted. */
export const REPORT_KEEP_MS = 90 * 24 * 60 * 60 * 1000;
/** The newest chat lines that go along with a report. */
export const REPORT_CHAT_LINES = 20;
/** The owner's list shows at most this many reports. */
export const REPORT_LIST_MAX = 200;
/** The owner's phone rings for a report at most once in this long, so nobody can make it ring all day. */
export const REPORT_RING_MS = 10 * 60 * 1000;

/** Every table the Directory keeps. */
export const SCHEMA = `
  CREATE TABLE IF NOT EXISTS players (
    hash TEXT PRIMARY KEY,
    username TEXT UNIQUE,
    name TEXT,
    last_seen INTEGER,
    created INTEGER NOT NULL
  );
  CREATE TABLE IF NOT EXISTS people (
    owner TEXT NOT NULL,
    other TEXT NOT NULL,
    last_at INTEGER NOT NULL,
    PRIMARY KEY (owner, other)
  );
  CREATE TABLE IF NOT EXISTS invites (
    id TEXT PRIMARY KEY,
    to_hash TEXT NOT NULL,
    from_hash TEXT NOT NULL,
    code TEXT NOT NULL,
    clock TEXT,
    seat TEXT NOT NULL,
    created INTEGER NOT NULL
  );
  CREATE INDEX IF NOT EXISTS invites_to ON invites (to_hash, created);
  CREATE TABLE IF NOT EXISTS phones (
    hash TEXT PRIMARY KEY,
    token TEXT NOT NULL,
    sandbox INTEGER NOT NULL,
    updated INTEGER NOT NULL
  );
  CREATE INDEX IF NOT EXISTS phones_token ON phones (token);
  CREATE TABLE IF NOT EXISTS blocks (
    owner TEXT NOT NULL,
    other TEXT NOT NULL,
    created INTEGER NOT NULL,
    PRIMARY KEY (owner, other)
  );
  CREATE INDEX IF NOT EXISTS blocks_other ON blocks (other);
  CREATE TABLE IF NOT EXISTS reports (
    id TEXT PRIMARY KEY,
    created INTEGER NOT NULL,
    code TEXT NOT NULL,
    reason TEXT NOT NULL,
    reporter TEXT,
    reported TEXT,
    reporter_name TEXT,
    reported_name TEXT,
    chat TEXT
  );
  CREATE INDEX IF NOT EXISTS reports_created ON reports (created);
  CREATE TABLE IF NOT EXISTS stopped (
    hash TEXT PRIMARY KEY,
    created INTEGER NOT NULL
  );
  CREATE TABLE IF NOT EXISTS report_ring (
    one INTEGER PRIMARY KEY CHECK (one = 1),
    hash TEXT NOT NULL,
    rang INTEGER NOT NULL DEFAULT 0
  );
`;

/** `owner` blocks `other`: challenges waiting between them go, and neither stays in the other's list of people. */
export function block(sql, owner, other, now) {
  if (!owner || !other || owner === other) return false;
  sql.exec("INSERT INTO blocks (owner, other, created) VALUES (?, ?, ?) ON CONFLICT (owner, other) DO NOTHING", owner, other, now);
  sql.exec(
    "DELETE FROM invites WHERE (to_hash = ? AND from_hash = ?) OR (to_hash = ? AND from_hash = ?)",
    owner, other, other, owner,
  );
  sql.exec("DELETE FROM people WHERE (owner = ? AND other = ?) OR (owner = ? AND other = ?)", owner, other, other, owner);
  return true;
}

export function unblock(sql, owner, other) {
  if (!owner || !other) return false;
  sql.exec("DELETE FROM blocks WHERE owner = ? AND other = ?", owner, other);
  return true;
}

/** True when `a` blocked `b`. */
export function hasBlocked(sql, a, b) {
  return sql.exec("SELECT COUNT(*) AS n FROM blocks WHERE owner = ? AND other = ?", a, b).one().n > 0;
}

/** Everyone this player must not meet: those they blocked and those who blocked them. */
export function blockedWith(sql, hash) {
  const rows = sql.exec(
    "SELECT other AS hash FROM blocks WHERE owner = ? UNION SELECT owner AS hash FROM blocks WHERE other = ?",
    hash, hash,
  ).toArray();
  return rows.map((row) => row.hash);
}

/**
 * Keeps one report for the owner to read, and drops those older than REPORT_KEEP_MS.
 * `report` is { code, reason, by, reporter, reported, reporterName, reportedName, chat: [{ seat, text, at }] },
 * with `by` the reporter's seat: each chat line is kept with who wrote it, "reporter" or "reported".
 */
export function saveReport(sql, id, report, now) {
  sql.exec("DELETE FROM reports WHERE created < ?", now - REPORT_KEEP_MS);
  const lines = Array.isArray(report.chat) ? report.chat.slice(-REPORT_CHAT_LINES) : [];
  const chat = report.by ? lines.map((line) => ({ ...line, by: line.seat === report.by ? "reporter" : "reported" })) : lines;
  sql.exec(
    `INSERT INTO reports (id, created, code, reason, reporter, reported, reporter_name, reported_name, chat)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    id, now, String(report.code), String(report.reason), report.reporter ?? null, report.reported ?? null,
    report.reporterName ?? null, report.reportedName ?? null, JSON.stringify(chat),
  );
}

/**
 * The owner stops a player from playing online (Terms, "Playing with other people"): their name,
 * @username and challenges go at once. Only the player's code is kept, so the stop outlasts a new name.
 */
export function stop(sql, hash, now) {
  if (!hash) return false;
  sql.exec("INSERT INTO stopped (hash, created) VALUES (?, ?) ON CONFLICT (hash) DO NOTHING", hash, now);
  sql.exec("UPDATE players SET username = NULL, name = NULL WHERE hash = ?", hash);
  sql.exec("DELETE FROM invites WHERE from_hash = ? OR to_hash = ?", hash, hash);
  return true;
}

/** Lets a stopped player back. */
export function allow(sql, hash) {
  sql.exec("DELETE FROM stopped WHERE hash = ?", hash);
}

export function isStopped(sql, hash) {
  return Boolean(hash) && sql.exec("SELECT COUNT(*) AS n FROM stopped WHERE hash = ?", hash).one().n > 0;
}

/** The player a report is about, by the report's id; null for a browser player, and once they deleted their account. */
export function reportedIn(sql, id) {
  return sql.exec("SELECT reported FROM reports WHERE id = ?", id).toArray()[0]?.reported ?? null;
}

/**
 * The player whose phone rings when someone is reported: the app's owner, named on the owner's page.
 * Kept by the player's code, not the username: a username the owner gives up can be taken by anyone.
 */
export function setOwner(sql, hash) {
  sql.exec("DELETE FROM report_ring");
  if (hash) sql.exec("INSERT INTO report_ring (one, hash) VALUES (1, ?)", hash);
}

export function ownerHash(sql) {
  return sql.exec("SELECT hash FROM report_ring").toArray()[0]?.hash ?? null;
}

/** Whose phone to ring for a report that just came in, or null: the owner's, once in REPORT_RING_MS however many come. */
export function ringForReport(sql, now) {
  const row = sql.exec("SELECT hash, rang FROM report_ring").toArray()[0];
  if (!row || now - row.rang < REPORT_RING_MS) return null;
  sql.exec("UPDATE report_ring SET rang = ?", now);
  return row.hash;
}

/** The newest reports, for the owner. Usernames are looked up when the player still has one. */
export function listReports(sql, now, limit = REPORT_LIST_MAX) {
  const rows = sql.exec(
    `SELECT r.*, a.username AS reporter_username, b.username AS reported_username,
            (SELECT COUNT(*) FROM reports x WHERE x.reported IS NOT NULL AND x.reported = r.reported) AS against,
            (SELECT COUNT(*) FROM stopped s WHERE s.hash = r.reported) AS is_stopped
       FROM reports r
       LEFT JOIN players a ON a.hash = r.reporter
       LEFT JOIN players b ON b.hash = r.reported
      WHERE r.created >= ?
      ORDER BY r.created DESC LIMIT ?`,
    now - REPORT_KEEP_MS, Math.max(1, Math.min(REPORT_LIST_MAX, limit)),
  ).toArray();
  return rows.map((row) => ({
    id: row.id,
    at: new Date(row.created).toISOString(),
    code: row.code,
    reason: row.reason,
    reporter: { name: row.reporter_name, username: row.reporter_username ?? null },
    reported: {
      name: row.reported_name,
      username: row.reported_username ?? null,
      reportsAgainst: row.against,
      // Null when there's no player to stop: someone in a browser, or an account deleted since.
      stopped: row.reported ? row.is_stopped > 0 : null,
    },
    chat: JSON.parse(row.chat || "[]"),
  }));
}

/**
 * Deletes everything the Directory keeps about one player: the username and name, the people they played,
 * challenges to and from them, the phone that got their alerts, and blocks either way.
 * Reports stay until they age out, but no longer tied to the player: only the names typed at the time remain.
 */
export function forget(sql, hash) {
  sql.exec("DELETE FROM players WHERE hash = ?", hash);
  sql.exec("DELETE FROM people WHERE owner = ? OR other = ?", hash, hash);
  sql.exec("DELETE FROM invites WHERE to_hash = ? OR from_hash = ?", hash, hash);
  sql.exec("DELETE FROM phones WHERE hash = ?", hash);
  sql.exec("DELETE FROM blocks WHERE owner = ? OR other = ?", hash, hash);
  sql.exec("DELETE FROM report_ring WHERE hash = ?", hash);
  sql.exec("UPDATE reports SET reporter = NULL WHERE reporter = ?", hash);
  sql.exec("UPDATE reports SET reported = NULL WHERE reported = ?", hash);
}
