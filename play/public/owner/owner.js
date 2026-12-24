// The owner's page for player reports: reads them (GET /api/admin/reports), stops a player or lets
// them back (POST /api/admin/stop), and picks whose phone rings (POST /api/admin/owner). PROTOCOL.md, "Reports".
//
// Everything a player typed goes in as text, never as HTML. The key lives only in this tab; the
// phone's own password keeper remembers it.

const REASONS = { name: "Offensive name", chat: "Offensive chat", cheating: "Cheating" };
const byId = (id) => document.getElementById(id);
let key = "";

/** Asks the server as the owner: { ok, body }, with a line to show in body.message when it says no. */
async function ask(method, path, body) {
  try {
    const response = await fetch(path, {
      method,
      headers: { authorization: `Bearer ${key}`, ...(body ? { "content-type": "application/json" } : {}) },
      body: body ? JSON.stringify(body) : undefined,
      cache: "no-store",
    });
    const answer = await response.json();
    if (response.status === 401) answer.message = "That isn't the key.";
    if (response.status === 404 && path.endsWith("/reports")) {
      answer.message = "No key is set on the server yet: add the secret ADMIN_KEY (24 letters or more) in Cloudflare.";
    }
    return { ok: response.ok, body: answer };
  } catch {
    return { ok: false, body: { message: "Can't reach the server. Try again." } };
  }
}

/** An element with a class and its text or children. */
function make(tag, className, ...children) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  element.append(...children);
  return element;
}

const who = (player) => (player.username ? `${player.name || "A player"} (@${player.username})` : player.name || "A player");

function reportCard(report) {
  const { reported } = report;
  const card = make("article", "card");
  card.append(make("h2", "", `${REASONS[report.reason] ?? "Report"}: ${who(reported)}`));
  const when = new Date(report.at).toLocaleString([], { dateStyle: "medium", timeStyle: "short" });
  const times = reported.reportsAgainst > 1 ? ` This player was reported ${reported.reportsAgainst} times.` : "";
  card.append(make("p", "facts", `${when}, game ${report.code}. Sent by ${who(report.reporter)}.${times}`));
  if (report.chat.length > 0) {
    const chat = make("ul", "chat");
    for (const line of report.chat) {
      const speaker = line.by === "reported" ? reported.name : line.by === "reporter" ? report.reporter.name : line.seat === "white" ? "White" : "Black";
      chat.append(make("li", line.by ?? "", make("b", "", `${speaker || "A player"}: `), line.text));
    }
    card.append(chat);
  } else {
    card.append(make("p", "facts", "No chat in this game."));
  }
  card.append(reported.stopped === null
    ? make("p", "note", "There is no player to stop: they played in a browser, or deleted their account.")
    : stopButton(report));
  return card;
}

/** "Stop this player", asked twice before it does it; or "Let this player back". */
function stopButton(report) {
  const box = make("div", "");
  const button = make("button", "");
  const note = make("p", "note");
  note.setAttribute("role", "status");
  let sure = false;
  const show = () => {
    const { stopped } = report.reported;
    button.className = stopped ? "quiet" : sure ? "sure" : "";
    button.textContent = stopped ? "Let this player back" : sure ? "Yes, stop this player" : "Stop this player";
  };
  button.type = "button";
  button.addEventListener("click", async () => {
    const { stopped } = report.reported;
    if (!stopped && !sure) {
      sure = true;
      note.textContent = "They can't play online any more, and their name and @username go. You can let them back later.";
      return show();
    }
    button.disabled = true;
    const answer = await ask("POST", "/api/admin/stop", { report: report.id, on: !stopped });
    button.disabled = false;
    sure = false;
    if (answer.ok) report.reported.stopped = answer.body.stopped;
    note.textContent = !answer.ok ? answer.body.message
      : answer.body.stopped ? "Stopped. They can finish a game that is under way, but can't chat or start another."
      : "They can play online again. They pick a new name and @username themselves.";
    show();
  });
  show();
  box.append(button, note);
  return box;
}

function showOwner(owner) {
  byId("phone-now").textContent = !owner
    ? "Nobody's phone rings yet when a player is reported."
    : owner.phone
      ? `${owner.username ? `@${owner.username}` : "Your phone"} is told when a player is reported.`
      : `${owner.username ? `@${owner.username}` : "That player"} is chosen, but the app may not show alerts on that phone. Open the app, send a friend a challenge, and tap Allow.`;
}

async function openReports() {
  const answer = await ask("GET", "/api/admin/reports");
  if (!answer.ok) {
    byId("open-note").textContent = answer.body.message ?? "Something went wrong. Try again.";
    return;
  }
  const { owner, reports } = answer.body;
  showOwner(owner);
  // Once the phone is set up, the reports come first.
  if (owner && owner.phone) byId("inside").append(byId("phone"));
  byId("count").textContent = reports.length === 0 ? "No reports in the last 90 days" : reports.length === 1 ? "1 report" : `${reports.length} reports, newest first`;
  byId("reports").replaceChildren(...reports.map(reportCard));
  byId("inside").hidden = false;
  // The form goes away and the address changes: that's when a phone offers to save the key.
  byId("open").remove();
  history.replaceState(null, "", "/owner/#reports");
}

byId("open").addEventListener("submit", async (event) => {
  event.preventDefault();
  key = byId("key").value.trim();
  const button = event.target.querySelector("button");
  button.disabled = true;
  byId("open-note").textContent = "Opening…";
  await openReports();
  button.disabled = false;
});

byId("phone").addEventListener("submit", async (event) => {
  event.preventDefault();
  const button = event.target.querySelector("button");
  button.disabled = true;
  const answer = await ask("POST", "/api/admin/owner", { username: byId("username").value.trim() });
  button.disabled = false;
  if (answer.ok) showOwner(answer.body.owner);
  byId("phone-note").textContent = !answer.ok ? answer.body.message : answer.body.owner.phone ? "Done. That phone rings now, to show that it works." : "";
});
