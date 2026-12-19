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
 * `report` is { code, reason, reporter, reported, reporterName, reportedName, chat: [{ seat, text, at }] }.
 */
export function saveReport(sql, id, report, now) {
  sql.exec("DELETE FROM reports WHERE created < ?", now - REPORT_KEEP_MS);
  const chat = Array.isArray(report.chat) ? report.chat.slice(-REPORT_CHAT_LINES) : [];
  sql.exec(
    `INSERT INTO reports (id, created, code, reason, reporter, reported, reporter_name, reported_name, chat)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    id, now, String(report.code), String(report.reason), report.reporter ?? null, report.reported ?? null,
    report.reporterName ?? null, report.reportedName ?? null, JSON.stringify(chat),
  );
}

/** The newest reports, for the owner. Usernames are looked up when the player still has one. */
export function listReports(sql, now, limit = REPORT_LIST_MAX) {
  const rows = sql.exec(
    `SELECT r.*, a.username AS reporter_username, b.username AS reported_username,
            (SELECT COUNT(*) FROM reports x WHERE x.reported IS NOT NULL AND x.reported = r.reported) AS against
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
    reported: { name: row.reported_name, username: row.reported_username ?? null, reportsAgainst: row.against },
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
  sql.exec("UPDATE reports SET reporter = NULL WHERE reporter = ?", hash);
  sql.exec("UPDATE reports SET reported = NULL WHERE reported = ?", hash);
}
