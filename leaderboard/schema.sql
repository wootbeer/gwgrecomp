-- Geometry Wars: Galaxies online leaderboards (Cloudflare D1).
-- Apply with: npx wrangler d1 execute gwg-leaderboard --remote --file=schema.sql

-- One row per install. id is a hash of the install's secret key, so the
-- secret never leaves the player's computer in a readable form after the
-- first request and cannot be read back from the database.
CREATE TABLE IF NOT EXISTS players (
  id      TEXT PRIMARY KEY,
  name    TEXT NOT NULL,
  created INTEGER NOT NULL,
  updated INTEGER NOT NULL,
  banned  INTEGER NOT NULL DEFAULT 0
);

-- Each player's best score per board. A board is one of the game's high
-- score tables (a planet in a galaxy, or a mode); see src/boards.js.
CREATE TABLE IF NOT EXISTS scores (
  board   INTEGER NOT NULL,
  player  TEXT NOT NULL,
  score   INTEGER NOT NULL,
  updated INTEGER NOT NULL,
  PRIMARY KEY (board, player)
);
-- Builds before 2026-12-29 sent scores with the player's profile in the two bits
-- above them: take it out of any that are here. (Nothing to do the next time.)
UPDATE scores SET score = ((score / 25) & 1073741823) * 25 WHERE score > 26843545575;
CREATE INDEX IF NOT EXISTS scores_by_rank ON scores (board, score DESC, updated ASC);

-- Requests per client address per minute, for a simple rate limit.
CREATE TABLE IF NOT EXISTS rate (
  key    TEXT PRIMARY KEY,
  window INTEGER NOT NULL,
  count  INTEGER NOT NULL
);
