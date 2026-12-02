// A tiny stand-in for the Day 23 to-do list API, for trying the daily guide
// on a laptop before the real one is up. One made-up list, `fake-list-1`,
// kept in memory and fresh each run.
//
//   node scripts/fake-day23.mjs            # listens on :8788
//   DAY23_API=http://localhost:8788/day23/api/v1 in workers/api/.dev.vars
import { createServer } from "node:http";

const PORT = Number(process.env.PORT || 8788);
const BASE = "/day23/api/v1";

const item = (id, title, card, time, note = null) => ({ id, title, card, time, note, done: false, doneAt: null, doneBy: null });
const lists = {
  "fake-list-1": [
    item("i1", "Morning tablets", "medicine", "08:00", "The blue box by the kettle"),
    item("i2", "Glass of water", "water", "10:00"),
    item("i3", "Soup for lunch", "food", "12:30"),
    item("i4", "Short walk to the gate", "walk", "15:00"),
    item("i5", "Evening tablets", "medicine", "18:00"),
  ],
};

const ukDate = () => new Intl.DateTimeFormat("en-CA", { timeZone: "Europe/London" }).format(new Date());
const next = (items) => items.find((i) => !i.done) ?? null;
const send = (res, status, body) => {
  res.writeHead(status, { "Content-Type": "application/json" });
  res.end(JSON.stringify(body));
};

createServer(async (req, res) => {
  const match = new RegExp(`^${BASE}/lists/([^/]+)/(today|tap)$`).exec(new URL(req.url, "http://x").pathname);
  const items = match && lists[match[1]];
  if (!items) return send(res, 404, { error: "not_found" });
  if (match[2] === "today" && req.method === "GET") return send(res, 200, { date: ukDate(), now: next(items), items });
  if (match[2] === "tap" && req.method === "POST") {
    let raw = "";
    for await (const chunk of req) raw += chunk;
    const { card, by } = JSON.parse(raw || "{}");
    if (card === "medicine" && by === "mum") return send(res, 409, { error: "medicine_needs_tap" });
    const hit = items.find((i) => !i.done && i.card === card) ?? null;
    if (hit) Object.assign(hit, { done: true, doneAt: new Date().toISOString(), doneBy: by });
    console.log(`tap ${card} by ${by}: ${hit ? `ticked ${hit.title}` : "nothing waiting"}`);
    return send(res, 200, { ticked: hit, next: next(items) });
  }
  send(res, 405, { error: "method_not_allowed" });
}).listen(PORT, () => console.log(`Fake Day 23 on http://localhost:${PORT}${BASE}/lists/fake-list-1/today`));
