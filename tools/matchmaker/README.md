# Netplay join codes

`worker.js` is a small Cloudflare Worker that gives a hosting game a six
letter join code and swaps the two players' addresses when the other player
types it. Game traffic never goes through it; once both games have the
other's addresses they connect to each other directly (UDP hole punching).
It runs on Cloudflare's free plan.

## Setting it up

The builds already point at `https://gwg-match.wootbeer.workers.dev` (and
the leaderboards at `https://gwg-leaderboard.wootbeer.workers.dev`), so it
only has to be deployed to that account, once. On Windows, with Node.js 20
or newer (https://nodejs.org):

```powershell
.\tools\deploy-cloudflare.ps1
```

It signs wrangler in to Cloudflare in the browser (skipped if you already
are, as for another project's Workers), deploys this Worker, makes the
leaderboard database the first time, deploys the leaderboard Worker, and
checks both answer. Run it again after changing either Worker. Commit
`leaderboard/wrangler.toml` afterwards if the script wrote the database id
into it (the id isn't a secret).

By hand: `npx wrangler deploy` here, and the steps in leaderboard/README.md.
Another account or subdomain: `make tools MATCHMAKER_URL=...`
(`-MatchmakerUrl` for tools/build-windows.ps1, `-PmatchmakerUrl` for
Android), or `GWG_MATCHMAKER=...` for one launch.

`npx wrangler deploy` again after changing `worker.js`.

## What it does

| Request | Answer |
| --- | --- |
| `/host?addr=&local=&v=[&public=1&name=]` | `CODE TOKEN` |
| `/poll?code=&token=[&players=]` | `waiting`, or each joiner's `ADDR LOCAL SEEN`, a line each (up to three) |
| `/join?code=&addr=&local=&v=` | the host's `ADDR LOCAL SEEN`; 404 `no game`, 409 `version` |
| `/close?code=&token=` | `closed` |
| `/list?v=` | the public games on that build, `CODE<tab>PLAYERS<tab>NAME` a line each (full ones left out) |

`ADDR` is what the game's STUN request found (`-` if none), `LOCAL` its
address on its own network, `SEEN` the address the request came from with
the game's UDP port (which works when the host forwarded the port). Each
game is a Durable Object that deletes itself 15 minutes after the host's
last poll, or when the host's game starts or stops hosting. A game uses about
one request every two seconds while the host waits, well inside the free plan's 100,000 a day.

## Trying it locally

```
npx wrangler dev --port 8787
```
and launch both games with `GWG_MATCHMAKER=http://127.0.0.1:8787`.

## Testing it

```
node tools/matchmaker/test.mjs
```

from the top of the repository (Node.js 20 or newer, nothing to install).
It runs `worker.js` with in-memory stand-ins for the Durable Objects and a
fake clock, and sends nothing over the network. Run it before deploying a
change. Another copy of the worker: give its path as the argument.

## Public games

In the game: **Public game** on the Netplay page (with a lobby name) lists
a host's game; **Browse public games** shows the list (every 15 seconds, or
Refresh), and Join joins one by its code. The list carries the code, the
player count and the name only: no addresses are shown to anyone when
joining by code or from the list (the games do swap addresses to connect
directly, but they're kept off the screen; the host's own are under a
closed "Join without a code" fold).

A host with Public on is listed under its lobby name (letters, digits,
spaces and a little punctuation, 24 characters at most, cleaned here and in
the game) in one more Durable Object, `Directory`. The host's polls refresh
its entry and player count (every 10 seconds at most); it goes when the
host's game starts or it stops hosting, or 30 seconds after the last poll.
One address can list eight new games every 10 minutes (over IPv6, one /64
network counts as one address). The game's Join panel asks for the list every 15 seconds while it's open.
