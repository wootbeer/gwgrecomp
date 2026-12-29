# Online leaderboards

A small Cloudflare Worker and D1 database that hold the best scores players
send from gwgrecomp. Both fit in Cloudflare's free plan (100,000 Worker
requests and 100,000 D1 writes a day). The port sends a score only when a
player beats their own best, so a day of play is a handful of requests.

The port is off by default: a player turns it on under **Settings > Online**
(or `leaderboard=true` in `config.ini`), and it needs a server address. A
build can carry one (see "Building it into the port" below).

## What it stores

- `players`: one row per install, with the name shown on the boards. Its id
  is a hash of a random key the port makes on first use (kept in
  `user/leaderboard.ini`), so the key can't be read back from the server.
- `scores`: each player's best per board.
- `rate`: request counts per client address per minute (the address is
  hashed), for the rate limit.

No email, account or IP address is kept.

## Deploying (once)

On Windows, `.\tools\deploy-cloudflare.ps1` does all of this (and the
join-code Worker) in one go; see tools/matchmaker/README.md. By hand:

You need a Cloudflare account (free) and Node.js 20 or newer.

```bash
cd leaderboard
```

```bash
npm install
```

```bash
npx wrangler login
```

```bash
npx wrangler d1 create gwg-leaderboard
```

Copy the `database_id` it prints into `wrangler.toml`, replacing the zeros.

```bash
npx wrangler d1 execute gwg-leaderboard --remote --file=schema.sql
```

```bash
npx wrangler deploy
```

It prints the Worker's address, such as
`https://gwg-leaderboard.<your-subdomain>.workers.dev`. Opening it in a
browser shows the boards.

Optional: an admin token, to remove a cheater's scores.

```bash
npx wrangler secret put ADMIN_TOKEN
```

```bash
curl -X DELETE -H "Authorization: Bearer <token>" "https://<worker>/v1/players/<player id>?ban=1"
```

`?ban=1` also stops that install sending again; without it only the scores go.

## Building it into the port

Give the build the Worker's address and players only have to tick the box:

```bash
make tools LEADERBOARD_URL=https://gwg-leaderboard.<your-subdomain>.workers.dev
```

```powershell
.\tools\build-windows.ps1 tools -LeaderboardUrl https://gwg-leaderboard.<your-subdomain>.workers.dev
```

```bash
cd android && ./gradlew assembleRelease -PleaderboardUrl=https://gwg-leaderboard.<your-subdomain>.workers.dev
```

(CMake itself: `-DMODERNGEKKO_LEADERBOARD_URL=...`.)

Without it, players type the address in **Settings > Online > Server**.

## Trying it locally

```bash
npm test
```

runs the Worker's tests on Node's built-in SQLite. To run the real thing
on your machine:

```bash
npx wrangler d1 execute gwg-leaderboard --local --file=schema.sql
```

```bash
npx wrangler dev
```

Then play with `--leaderboard --leaderboard-url http://127.0.0.1:8787`.

## API

| Request | Does |
|-|-|
| `POST /v1/scores` | `{"key": "...", "name": "...", "scores": [{"board": 4, "score": 125000}]}`: keeps each score that beats the player's best; answers with the player id, and with `"ranks": true` their rank on each board |
| `GET /v1/boards` | the boards that have scores, with player counts and top scores |
| `GET /v1/boards/<n>?limit=10&offset=0&me=<player id>` | a board's top scores (up to 100 a page), and the player's own rank with `me` |
| `GET /v1/tops` | every board's top ten, as the web page shows them |
| `GET /v1/players/<player id>` | a player's bests and ranks |
| `GET /` | the web page |

Limits: 20 posts and 120 reads per address per minute (`wrangler.toml`),
names up to 16 characters, 128 scores per post.

## Boards

The game keeps ten high scores for each of 102 tables in its save (from file
offset 0x78, 0x30 bytes apart). Each is a word: the score divided by 25 in
the low 30 bits, and above it the save's profile that made it (1-3, or 0 for
the game's made-up entries). A board is a table's index. The port reads the tables from RAM once a second and sends a
table's best that is a profile's when it beats what was sent before.

Table 1 is Retro Evolved. Tables 2-75 are the planets, system by system in
the order of the game's galaxy data (Alpha's CLAEIS, TRAINER DUO and TRAINER
EIS are 2-4; the co-op system is 66-75): the game picks a planet's table as
2 + the planets of the systems before it + the planet's place in its system
(code at 0x8005E4E4). The names in `src/boards.js` are the game's own. The
multiplayer modes keep a single score outside the tables, so they have no
board. Table 0 is the total of a profile's best on every planet. Tables
76-101 aren't known to be written.
