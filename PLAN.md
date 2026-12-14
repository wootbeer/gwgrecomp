# Geometry Wars: Galaxies (Wii) recomp: plan

Written 2026-12-14 so any session can pick up without re-deciding anything.

## Decisions (agreed with the project owner)

- **Toolchain**: [ModernGekko](https://github.com/ExpansionPak/ModernGekko)
  (GPL-3.0-or-later) as a submodule in `lib/ModernGekko`. It is Dolphin
  (the RecompCore fork in `vendor/dolphin`) with the JIT replaced by the
  statically recompiled game, and it pins its own
  [DolRecomp](https://github.com/ExpansionPak/DolRecomp) at
  `vendor/dolphin/DolRecomp`, so we do **not** add DolRecomp separately
  (two copies would drift). Our changes to either go in `lib-patches/`,
  applied at configure time, the same as btgarecomp.
- **License**: GPL-3.0, like btgarecomp.
- **No game data in the repo or the release.** The user supplies their own
  disc image (ISO, RVZ, WBFS); we check it is RGLE7D and that `main.dol`
  matches the hash below.
- **darkuni/geometry-wars-wii-recomp is not credited and no code is taken
  from it.** Its notes may be read only to learn where things are in the
  game; we verify every address ourselves. Its build is known (by the
  owner) to have broken bloom and off anti-aliasing: our GX is Dolphin's,
  so the EFB-copy glow passes and AA should be correct by construction.
- **Platforms**: Windows, Linux, Steam Deck first; Android later.
- **Netplay**: lifted from btgarecomp `src/netplay/` (lockstep UDP through
  the host, join codes and public games via the Cloudflare matchmaker
  worker, UPnP, chat). Dolphin's own netplay is not used.
- **Controls**: gamepad (twin stick), WASD + mouse aim, real Wii Remote
  pointer optional; DesCore-style touch overlay on Android.
- **Android**: DesCore launcher and asset picker (ROM picker) and touch
  controls from the owner's Android projects (DesCore is in several of
  them; take it from wootbeer/gsrandroid), as in btgarecomp
  `android/PLAN.md`.
- **Online leaderboards**: the Nintendo WFC servers are gone. Replace them
  with our own Cloudflare Worker + D1 (free tier) by hooking the game's
  leaderboard submit/fetch at a high level, if that proves practical;
  otherwise drop them for now.
- **DS link (Lambda galaxy)**: no DS emulation. Provide an option that
  marks the DS connection as done so Lambda unlocks, by finding the
  unlock flag in the save or the check in the code. DS download play
  (`files/*/main.srl`) is dropped.

## The game

| | |
|-|-|
| Game ID | RGLE7D (title 00010000-52474C45), revision 0 |
| `main.dol` SHA-1 | `a09042346f63a1569fe51b5a6da8b65e2c4f31db` |
| Entry | 0x8000403C |
| Text | T0 0x80004000 (0x24E0), T1 0x8000BA00 (0x1DE960) |
| BSS | 0x802396C0 (0x191B48) |
| SDK | RVL SDK 2006-11 / 2007-05 (OS, DVD, GX, AX, WPAD, KPAD, NAND, SO, NWC24, MP/MPDL), NW4R sound, HBM, DWC (GameSpy gamestats) |
| Symbols | none shipped (no MAP) |

Engine notes to verify:
- Game sources are named `cGameWii.cpp`, `cGraphicsWii.cpp`,
  `AudioManagerWii.cpp`, `NetworkWii.cpp`.
- Frames are pipelined with GX draw-sync tokens and breakpoints; the
  emulated GP must really stop at the breakpoint (Dolphin does).
- Glow is built from EFB copies each frame.
- Classic Controller and Nunchuk are read with raw `WPADRead`, which is
  where input (and netplay's per-frame input exchange) should hook in.
- Leaderboards: DWC GameSpy `gamestats` / `gamestats2` hosts.

## Phases

1. **Boot**: build ModernGekko, recompile `main.dol`, reach the title
   screen on Linux (done 2026-12-14: fully native, no interpreter
   fallback; intro, title, profile, galaxy map and a level all render,
   glow included), then Windows (MSVC, as ModernGekko's own CI builds it:
   `tools/build-windows.ps1`; CI builds the tools on Windows and Linux).
2. **Correctness**: steady 60 fps, glow/bloom and AA match the console,
   audio, saves (NAND in the user folder).
3. **Input**: the game reads a Classic Controller as twin stick (left
   stick moves, right stick aims and fires; confirmed 2026-12-14), so
   every player is a Wii Remote + Classic Controller
   (`lib-patches/ModernGekko/0002`, built with
   `MODERNGEKKO_WII_CLASSIC_CONTROLLERS=ON`). Gamepads map by label (Xbox A
   is Classic A). Player 1 also has the keyboard: WASD moves, arrows aim
   and fire, Space bombs (Classic L, which the game bombs with; found
   2026-12-14), Return/Backspace A/B, Shift R, Q/E ZL/ZR, Esc +, Tab -,
   IJKL D-pad. To do: confirm the bindings
   on Windows (DInput key names) and with a real pad; mouse aim (the
   right stick pointed from the ship to the cursor, which needs the ship's
   screen position from the game); a real Wii Remote's pointer; a
   remapping screen.
4. **Port features**: our launcher and menus (ROM picker, settings),
   widescreen, resolution, bloom intensity/modern bloom option, screen
   filters, portable mode, command line, Add to Steam, Steam Deck profile.
5. **Lambda unlock option** and **leaderboards** (Cloudflare).
   - Lambda is a *system* on the galaxy map, locked with "To unlock
     connect to DS Game"; syncing a DS ("Sync your DS and Wii to Unlock
     %SOLAR%") leads to "Do you wish to unlock the %SOLAR% system?". So
     the game keeps an unlock state for it, in the profile save
     (`gwgsave.dat` in the title's NAND data, 5568 bytes) and in memory.
   - Text is in `files/Lang*.bin`: a 16-byte header (count at +8), then
     16-byte entries (32-bit ID, two 16-bit fields, absolute offset of a
     UTF-16BE string), then the strings. The DS lock message's ID is
     0xBFE93AC1. IDs are not literals in the DOL (hashed from names at
     run time), so find the state dynamically: read memory with the
     automation commands while the map shows Lambda locked, and compare
     with other systems' states.
   - Found 2026-12-14 (addresses from one run on the galaxy map; heap
     addresses may move): the galaxy has 10 systems, Alpha (open), Beta
     to Kappa (locked by Geom cost: 10,000, 30,000, 50,000, 90,000,
     145,000, 200,000, 300,000, 550,000), then Lambda ("To unlock
     connect to DS Game", 7 planets). Their definitions are a heap table
     of 0x20-byte records (at 0x9113FB7C that run): +0 cost, +4 planet
     list, +8 type (6 Alpha to Theta, 0 Kappa, 2 Lambda and an 11th
     hidden system of 10 planets), +C planet count, +10 name/text ID.
     Writing 6 into Lambda's type changed nothing on the map, so the
     unlock state is per profile.
   - The live profile is a copy of `gwgsave.dat` in MEM1 (at 0x8027AB68
     that run; the same bytes as the file apart from the header's first
     two words and the play time at +0x58); MEM2 holds the buffer that
     is written to NAND. The save's first two words are a pointer and a
     check value that is not a plain CRC32, so change the live copy, not
     the file. The Geom balance is not in header words +0x08 to +0x64.
     Next: earn a known number of Geoms (or unlock Beta legitimately)
     and diff memory to learn how an unlock is stored, then do the same
     for Lambda. Use screenshots after each menu step: blind presses
     drift (one run ended in the drone shop).
   - Leaderboards go through DWC GameSpy (`gamestats`/`gamestats2` at
     `*.gs.nintendowifi.net`); hook the game's submit/fetch, not the
     protocol.
6. **Netplay**: btgarecomp's session layer; inputs exchanged at
   `WPADRead`; deterministic seeds (RNG/time) across PCs.
7. **Android**: arm64 ModernGekko, DesCore launcher and touch controls.
