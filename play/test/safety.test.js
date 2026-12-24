// Block, report and "delete my account" against a real SQLite database (Node's own),
// standing in for the Directory's storage.

import assert from "node:assert/strict";
import { test } from "node:test";
import { DatabaseSync } from "node:sqlite";
import * as safety from "../src/safety.js";

/** The Durable Object's sql.exec(query, ...values), over node:sqlite. */
function fakeSql() {
  const db = new DatabaseSync(":memory:");
  return {
    exec(query, ...values) {
      if (values.length === 0) {
        if (/^\s*(SELECT|PRAGMA)/i.test(query)) {
          const rows = db.prepare(query).all();
          return { toArray: () => rows, one: () => rows[0] };
        }
        db.exec(query);
        return { toArray: () => [], one: () => undefined };
      }
      const statement = db.prepare(query);
      const rows = /^\s*SELECT/i.test(query) ? statement.all(...values) : (statement.run(...values), []);
      return { toArray: () => rows, one: () => rows[0] };
    },
  };
}

const T0 = 1_792_756_800_000;
const DAY = 24 * 60 * 60 * 1000;
const A = "a".repeat(64);
const B = "b".repeat(64);
const C = "c".repeat(64);

function world() {
  const sql = fakeSql();
  sql.exec(safety.SCHEMA);
  for (const [hash, username] of [[A, "alex"], [B, "bo"], [C, "cy"]]) {
    sql.exec("INSERT INTO players (hash, username, name, last_seen, created) VALUES (?, ?, ?, ?, ?)", hash, username, username, T0, T0);
    sql.exec("INSERT INTO phones (hash, token, sandbox, updated) VALUES (?, ?, 0, ?)", hash, `token-${username}`, T0);
  }
  const pairs = [[A, B], [B, A], [A, C], [C, A], [B, C], [C, B]];
  for (const [owner, other] of pairs) sql.exec("INSERT INTO people (owner, other, last_at) VALUES (?, ?, ?)", owner, other, T0);
  let n = 0;
  for (const [to, from] of pairs) {
    n += 1;
    sql.exec("INSERT INTO invites (id, to_hash, from_hash, code, clock, seat, created) VALUES (?, ?, ?, ?, 'null', 'black', ?)", `i${n}`, to, from, `CODE${n}`, T0);
  }
  const count = (table, where = "1 = 1", ...values) => sql.exec(`SELECT COUNT(*) AS n FROM ${table} WHERE ${where}`, ...values).one().n;
  return { sql, count };
}

test("a block keeps two players apart, both ways, and clears what was between them", () => {
  const { sql, count } = world();
  assert.equal(safety.block(sql, A, B, T0), true);
  assert.equal(safety.block(sql, A, B, T0 + 1), true, "blocking twice is one block");
  assert.equal(count("blocks"), 1);
  assert.equal(safety.hasBlocked(sql, A, B), true);
  assert.equal(safety.hasBlocked(sql, B, A), false);
  assert.deepEqual(safety.blockedWith(sql, A), [B]);
  assert.deepEqual(safety.blockedWith(sql, B), [A], "the blocked player is kept away from the blocker too");
  assert.deepEqual(safety.blockedWith(sql, C), []);
  assert.equal(count("invites", "(to_hash = ? AND from_hash = ?) OR (to_hash = ? AND from_hash = ?)", A, B, B, A), 0);
  assert.equal(count("invites"), 4, "other players' challenges stay");
  assert.equal(count("people", "(owner = ? AND other = ?) OR (owner = ? AND other = ?)", A, B, B, A), 0);
  assert.equal(count("people"), 4);
});

test("nobody blocks themselves or nobody", () => {
  const { sql, count } = world();
  assert.equal(safety.block(sql, A, A, T0), false);
  assert.equal(safety.block(sql, A, null, T0), false);
  assert.equal(count("blocks"), 0);
});

test("unblocking opens the way again", () => {
  const { sql } = world();
  safety.block(sql, A, B, T0);
  safety.unblock(sql, A, B);
  assert.equal(safety.hasBlocked(sql, A, B), false);
  assert.deepEqual(safety.blockedWith(sql, B), []);
});

test("a report is kept with the game, both players, the reason and the recent chat", () => {
  const { sql } = world();
  const chat = Array.from({ length: 30 }, (_, i) => ({ seat: i % 2 ? "white" : "black", text: `line ${i}`, at: T0 + i }));
  safety.saveReport(sql, "r1", { code: "7KQ2XM", reason: "chat", reporter: A, reported: B, reporterName: "Alex", reportedName: "Bo", chat }, T0);
  safety.saveReport(sql, "r2", { code: "8KQ2XM", reason: "name", reporter: C, reported: B, reporterName: "Cy", reportedName: "Bo", chat: [] }, T0 + 1000);
  const list = safety.listReports(sql, T0 + 2000);
  assert.deepEqual(list.map((r) => r.id), ["r2", "r1"], "newest first");
  const first = list[1];
  assert.equal(first.code, "7KQ2XM");
  assert.equal(first.reason, "chat");
  assert.equal(first.at, new Date(T0).toISOString());
  assert.deepEqual(first.reporter, { name: "Alex", username: "alex" });
  assert.deepEqual(first.reported, { name: "Bo", username: "bo", reportsAgainst: 2, stopped: false });
  assert.equal(first.chat.length, safety.REPORT_CHAT_LINES);
  assert.equal(first.chat.at(-1).text, "line 29");
  // No player hash ever leaves storage.
  assert.equal(JSON.stringify(list).includes(A), false);
  assert.equal(JSON.stringify(list).includes(B), false);
});

test("a browser player's report is kept without a player", () => {
  const { sql } = world();
  safety.saveReport(sql, "r1", { code: "7KQ2XM", reason: "cheating", reporter: null, reported: null, reporterName: "Guest", reportedName: "Sam" }, T0);
  const [only] = safety.listReports(sql, T0);
  assert.deepEqual(only.reporter, { name: "Guest", username: null });
  assert.deepEqual(only.reported, { name: "Sam", username: null, reportsAgainst: 0, stopped: null }, "and there's nobody to stop");
  assert.deepEqual(only.chat, []);
});

test("each chat line says whether the reporter or the reported player wrote it", () => {
  const { sql } = world();
  const chat = [{ seat: "white", text: "hello", at: T0 }, { seat: "black", text: "you play badly", at: T0 + 1 }];
  safety.saveReport(sql, "r1", { code: "7KQ2XM", reason: "chat", by: "white", reporter: A, reported: B, chat }, T0);
  // From a room that doesn't say who reported (an older one): only the seats are known.
  safety.saveReport(sql, "r2", { code: "8KQ2XM", reason: "chat", reporter: A, reported: B, chat }, T0 + 1000);
  const [without, withSeat] = safety.listReports(sql, T0 + 2000);
  assert.deepEqual(withSeat.chat.map((line) => [line.by, line.text]), [["reporter", "hello"], ["reported", "you play badly"]]);
  assert.deepEqual(without.chat.map((line) => [line.by, line.seat]), [[undefined, "white"], [undefined, "black"]]);
});

test("the owner stops the player a report is about, and lets them back", () => {
  const { sql, count } = world();
  safety.saveReport(sql, "r1", { code: "7KQ2XM", reason: "chat", reporter: A, reported: B, reporterName: "Alex", reportedName: "Bo" }, T0);
  assert.equal(safety.reportedIn(sql, "r1"), B);
  assert.equal(safety.reportedIn(sql, "nope"), null);
  assert.equal(safety.isStopped(sql, B), false);
  assert.equal(safety.stop(sql, B, T0), true);
  assert.equal(safety.stop(sql, B, T0 + 1), true, "stopping twice is one stop");
  assert.equal(count("stopped"), 1);
  assert.equal(safety.isStopped(sql, B), true);
  assert.equal(safety.isStopped(sql, A), false, "nobody else is stopped");
  assert.equal(safety.isStopped(sql, null), false, "a browser player has no key to stop");
  // The name, the @username and the challenges either way go; everyone else's stay.
  assert.equal(count("players", "hash = ? AND username IS NULL AND name IS NULL", B), 1);
  assert.equal(count("players", "username IS NOT NULL"), 2);
  assert.equal(count("invites", "from_hash = ? OR to_hash = ?", B, B), 0);
  assert.equal(count("invites"), 2);
  assert.equal(safety.listReports(sql, T0)[0].reported.stopped, true);
  safety.allow(sql, B);
  assert.equal(safety.isStopped(sql, B), false);
  assert.equal(safety.listReports(sql, T0)[0].reported.stopped, false);
});

test("nobody and a deleted account can't be stopped", () => {
  const { sql, count } = world();
  assert.equal(safety.stop(sql, null, T0), false);
  assert.equal(count("stopped"), 0);
  safety.saveReport(sql, "r1", { code: "7KQ2XM", reason: "chat", reporter: A, reported: B }, T0);
  safety.forget(sql, B);
  assert.equal(safety.reportedIn(sql, "r1"), null);
  assert.equal(safety.listReports(sql, T0)[0].reported.stopped, null);
});

test("the owner's phone rings for a report, once in ten minutes, and follows the player, not the username", () => {
  const { sql } = world();
  assert.equal(safety.ringForReport(sql, T0), null, "nobody is chosen yet");
  safety.setOwner(sql, A);
  assert.equal(safety.ownerHash(sql), A);
  assert.equal(safety.ringForReport(sql, T0), A);
  assert.equal(safety.ringForReport(sql, T0 + safety.REPORT_RING_MS - 1), null, "a flood of reports is one ring");
  assert.equal(safety.ringForReport(sql, T0 + safety.REPORT_RING_MS), A);
  // The owner takes another username and a stranger takes the old one: still the owner's phone.
  sql.exec("UPDATE players SET username = ? WHERE hash = ?", "alexandra", A);
  sql.exec("UPDATE players SET username = ? WHERE hash = ?", "alex", C);
  assert.equal(safety.ringForReport(sql, T0 + 2 * safety.REPORT_RING_MS), A);
  safety.setOwner(sql, C);
  assert.equal(safety.ringForReport(sql, T0 + 2 * safety.REPORT_RING_MS + 1), C, "someone else chosen rings at once");
  safety.setOwner(sql, null);
  assert.equal(safety.ringForReport(sql, T0 + 9 * safety.REPORT_RING_MS), null);
  safety.setOwner(sql, C);
  safety.forget(sql, C);
  assert.equal(safety.ownerHash(sql), null, "delete my account takes it along");
});

test("reports are deleted after 90 days", () => {
  const { sql, count } = world();
  safety.saveReport(sql, "old", { code: "7KQ2XM", reason: "chat", reporter: A, reported: B }, T0);
  assert.equal(safety.listReports(sql, T0 + safety.REPORT_KEEP_MS + 1).length, 0, "an old report is not listed");
  safety.saveReport(sql, "new", { code: "8KQ2XM", reason: "chat", reporter: A, reported: B }, T0 + 91 * DAY);
  assert.equal(count("reports"), 1, "and the next report sweeps it away");
});

test("delete my account removes the username, friends, challenges, phone and blocks, and nobody else's", () => {
  const { sql, count } = world();
  safety.block(sql, A, C, T0);
  safety.block(sql, B, A, T0);
  safety.block(sql, B, C, T0);
  safety.saveReport(sql, "r1", { code: "7KQ2XM", reason: "chat", reporter: A, reported: B, reporterName: "Alex", reportedName: "Bo" }, T0);
  safety.forget(sql, A);
  assert.equal(count("players", "hash = ?", A), 0);
  assert.equal(count("people", "owner = ? OR other = ?", A, A), 0);
  assert.equal(count("invites", "to_hash = ? OR from_hash = ?", A, A), 0);
  assert.equal(count("phones", "hash = ?", A), 0);
  assert.equal(count("blocks", "owner = ? OR other = ?", A, A), 0);
  // The others are untouched.
  assert.equal(count("players"), 2);
  assert.equal(count("phones"), 2);
  assert.equal(count("blocks"), 1);
  // The username is free for anyone again.
  sql.exec("INSERT INTO players (hash, username, name, last_seen, created) VALUES (?, 'alex', 'New Alex', ?, ?)", "d".repeat(64), T0, T0);
  // A report they sent stays for the owner, with no username to lead back to them.
  const [report] = safety.listReports(sql, T0);
  assert.equal(report.reporter.name, "Alex");
  assert.equal(report.reporter.username, null);
  assert.equal(count("reports"), 1);
  assert.equal(count("reports", "reporter = ? OR reported = ?", A, A), 0);
});
