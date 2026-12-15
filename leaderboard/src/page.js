// The public page at /: every board's top ten, read from the API in the
// browser. Plain HTML and script, no build step.
import { MODES, PLANETS, SYSTEMS } from "./boards.js";

export function page() {
  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Geometry Wars: Galaxies leaderboards</title>
<style>
  :root { color-scheme: dark; --green: #80f252; --blue: #5aa8ff; }
  body { margin: 0; font: 16px/1.4 system-ui, sans-serif; background: #05070c; color: #e8ecf2; }
  header { padding: 24px 20px 8px; }
  h1 { margin: 0; font-size: 26px; color: var(--green); letter-spacing: .02em; }
  p.note { margin: 6px 0 0; color: #9aa4b2; }
  main { padding: 8px 20px 32px; }
  h3 { margin: 22px 0 10px; font-size: 15px; color: var(--green); text-transform: uppercase; letter-spacing: .08em; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); gap: 16px; }
  section { background: #0d1320; border: 1px solid #1d2a40; border-radius: 10px; padding: 12px 14px; }
  h2 { margin: 0 0 8px; font-size: 17px; color: var(--blue); }
  ol { margin: 0; padding: 0; list-style: none; }
  li { display: flex; gap: 10px; padding: 3px 0; border-top: 1px solid #142036; }
  li:first-child { border-top: 0; }
  .rank { width: 2ch; color: #9aa4b2; text-align: right; }
  .name { flex: 1; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .score { font-variant-numeric: tabular-nums; }
  .empty { color: #9aa4b2; }
</style>
</head>
<body>
<header>
  <h1>Geometry Wars: Galaxies leaderboards</h1>
  <p class="note">Best scores sent by the gwgrecomp port. Each player's best per board.</p>
</header>
<main id="boards"><p class="empty">Loading...</p></main>
<script>
const modes = ${JSON.stringify(MODES)};
const planets = ${JSON.stringify(PLANETS)};
const systems = ${JSON.stringify(SYSTEMS)};
const planetName = (b) => modes[b] || (planets[b] ? planets[b][0] : "Board " + b);
const systemOf = (b) => modes[b] || (planets[b] ? planets[b][1] : "Other");
const fmt = new Intl.NumberFormat();
function el(tag, cls, text) { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e; }
async function load() {
  const main = document.getElementById("boards");
  const list = await (await fetch("/v1/boards")).json();
  main.textContent = "";
  if (!list.boards || list.boards.length === 0) { main.append(el("p", "empty", "No scores yet.")); return; }
  const tops = await Promise.all(list.boards.map(async (b) => (await fetch("/v1/boards/" + b.board + "?limit=10")).json()));
  for (const system of [...systems, "Other"]) {
    const boards = tops.filter((t) => systemOf(t.board) === system);
    if (boards.length === 0) continue;
    main.append(el("h3", null, system));
    const grid = el("div", "grid");
    for (const top of boards) {
      const s = el("section");
      s.append(el("h2", null, planetName(top.board)));
      const ol = el("ol");
      for (const e of top.entries) {
        const li = el("li");
        li.append(el("span", "rank", e.rank), el("span", "name", e.name), el("span", "score", fmt.format(e.score)));
        ol.append(li);
      }
      s.append(ol);
      grid.append(s);
    }
    main.append(grid);
  }
}
load().catch(() => { document.getElementById("boards").textContent = "Could not load the boards."; });
</script>
</body>
</html>`;
}
