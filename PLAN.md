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
- **Online leaderboards**: the Nintendo WFC servers are gone. Replaced by
  our own Cloudflare Worker + D1 (free tier) in `leaderboard/`. **Done
  2026-12-15** (code; the server is not deployed yet): rather than hook the
  game's WFC submit/fetch, the port reads the save's high score tables from
  RAM and posts a player's new bests (details under step 5 below).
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

## Fixes from our other ports (snprecomp, warecomp, ortarecomp)

Those are N64 (RT64) and Xbox ports, so their renderer fixes don't carry over
as code: Dolphin has its own list of driver bugs and workarounds
(`VideoCommon/DriverDetails.cpp`, which covers Mali, Adreno, Intel and
PowerVR). Reviewed 2026-12-14. These ideas do apply:

Done:
- **MSVC huge functions** (ortarecomp 3ad82c3). Each 0x8000-byte block of
  generated game code is one function of about 40,000 lines, and MSVC leaves
  functions over its size limit unoptimised. `/d2OptimizeHugeFunctions` on
  the module (`lib-patches/dolphin/0001`, `ModernGekko/0003`, which also
  changes the module cache key). Slower builds. To check on Windows: build
  time and frame times.
- **Shader cache between runs** (warecomp, ortarecomp). ModernGekko asks
  Dolphin for a shader cache, but Dolphin couldn't make `Cache/Shaders`
  (it makes one folder level at a time and nothing made `Cache/`), so it was
  never saved. Fixed in `ModernGekko/0004`; checked on Linux: the second run
  loads the 2.3 MB cache.
- **Graphics API choice** (snprecomp's Windows Graphics API option). Dolphin's
  D3D11 and D3D12 renderers were built but not offered; now
  `backend=d3d11|d3d12` in config.ini (`ModernGekko/0005`). To do: in our
  menu; check on an Intel PC.

To do (Android unless noted):
- **Unsupported GPU message** (snprecomp, Mali-G52): done for every platform
  (2026-12-24, `ModernGekko/0063`): a start that fails says why in a window
  and exits with 3, and a custom GPU driver that failed is dropped at the
  next start. Still open: falling back to OpenGL ES.
- **Turnip** custom driver for older Adreno (ortarecomp): done (2026-12-15).
  Advanced > GPU driver. Offered on every GPU since 2026-12-24: there are
  such driver zips for Mali and Samsung's Xclipse too, untried here.
  The Java side (GpuDriverInstaller, from ortarecomp) unpacks a picked zip
  or .so into `user/GpuDrivers/<name>/Extracted/` with `library.txt`; the
  runner sets Dolphin's driver folders and `DriverLibName`, and Dolphin's
  VulkanLoader opens it with the hook libraries the APK now packs
  (`ModernGekko/0021`). A guard file made before the GPU starts and removed
  after 60 pictures turns the driver off at the next start if it never
  showed one. Not yet tried on a device.
- **Fast cores / performance hints** for the CPU and GPU threads (warecomp:
  36-55 fps to 51-59 on a Moto G 5G 2024): done
  (`src/runtime/android_perf.cpp`). Not yet measured on a phone.
- **Lighter defaults on phones** (warecomp): done (2026-12-24): a new
  install starts at 2x with FXAA instead of MSAA, 4x filtering and
  `shader_compile=background`. Saved settings are kept.
- **Log the GPU and driver**, and put them in crash reports: done for every
  platform (2026-12-24, `dolphin/0036`, `ModernGekko/0064`). Direct3D gives
  the GPU's name only.
- **Steady 30 fps option** for weak GPUs (ortarecomp): done (2026-12-24,
  `frame_rate=30`, dolphin's `VideoCommon/HalfFrameRate.h`): the game runs at
  full speed; every other frame's draws and texture copies are skipped and
  its picture isn't shown. On this machine's software renderer the drone
  select scenes ran up to about twice as fast. Parts the game itself draws at
  30 keep every frame. A one-off copy the game makes of the screen could
  miss its frame; none seen in ten scenes.
- **Shader build mode**: done (2026-12-24, `shader_compile`): ubershaders on
  PC, `background` on phones, where ubershaders are the heaviest shaders and
  some drivers fail on them (Adreno 619, Turnip in the sibling projects).
- **Quality** on the Display page sets resolution, anti-aliasing, filtering
  and frame rate at once.
- **Samsung's Game Booster / Android's game modes**: `game_mode_config.xml`
  turns off the system's own picture shrinking and frame rate cap.
- **Less spinning**: Dolphin's precision timer spun for 1 ms at each wait on
  Linux and Android; now 0.2 ms (heat and battery).
- Already right in Dolphin, checked against the sibling projects' fixes:
  optional Vulkan features are only used where present, a pipeline the driver
  fails to make is remembered and its draws skipped (Adreno 619, S24 Ultra),
  present wait isn't used (Moto G60), no descriptor indexing is needed
  (Mali-G52).

## Screen shape and sound (2026-12-14)

- **16:9 and 4:3 are the game's own.** It reads the Wii's aspect setting at
  boot (0x8001F75C; flag at 0x803C868C) and lays out the playfield, HUD and
  menus for it. 16:9 shows more of the playfield (its menu view is
  +-416 x +-228 against +-304 x +-228; horizontal factor 1.3684 = 416/304 at
  0x803C9964, copied into the cameras). `aspect=16:9|4:3|stretch` in
  config.ini sets the Wii setting and Dolphin's aspect mode
  (`ModernGekko/0006`).
- **True ultrawide (done 2026-12-14, `ModernGekko/0010`).** The playfield
  is projected on the CPU every frame (0x80016A64, 0x8001D6A8): screen x =
  320 + x * zoom * lens_x, y likewise with lens_y. A second widescreen
  check (0x8005A428, SCGetAspectRatio again) sets the lens factors once:
  4:3 both 0.575; 16:9 lens_x 0.4976 and lens_y 0.6635 (0x803C9F08/0C),
  stored at r13-0x6350/-0x634C (0x803C89B0/B4), widescreen flag at
  r13-0x6344. For a shape A: lens_x = lens_y * (4/3) / A, and the menu/HUD
  orthographic width (0x803C997C/80, +-416 in 16:9) = 416 * A / (16/9).
  Written every frame from the frame hook; Dolphin shows the picture at A
  with its custom stretch mode. `aspect=auto` (default) takes A from the
  window (at least 16:9), `aspect=21:9` etc. fix it. Checked at 21:9: the
  arena keeps its shape and height with more world at the sides; HUD and
  menu bars reach the screen edges; galaxy map, title and pause menu
  correct; live window resizing works.
  The 1.3684 factor (0x803C9964, struct 0x80252148+0x34, renderer +0x24C,
  camera +0x44) changes nothing visible and is left alone.
  To check on real hardware: mouse aim and a real Wii Remote pointer at
  21:9 (the automation pointer gave mixed results under Xvfb; one clean
  shot aimed at the right x).
- **Surround is the game's own too.** With the Wii set to Surround it sends
  Dolby Pro Logic II (CMD_OUTPUT_DPL2, checked). The game mixes the matrix
  into its stereo output even with Dolphin's DSP HLE, so Dolphin's Pro Logic
  II decoder (normally LLE only) is allowed with HLE (`dolphin/0002`).
  `sound=stereo|surround|prologic`. To do: listen on real 5.1 and headphones.

## Intro skip, portable mode, command line, icon (2026-12-14)

- **Intro skip** (`skip_intro=press|auto|off`, `ModernGekko/0007`). The
  intro is a static cSplashPage at 0x80272820: 0x80272828 is non-zero while
  it runs, 0x80273464 is the page (0-1 the Wii Remote safety screens,
  2-4 the logos) and 0x80273454 the page's timer in seconds. A per-frame hook
  in Dolphin's patch engine (`dolphin/0003`) taps Wii Remote A on the safety
  screens (they only end on A) and pushes the timer to 100 s on the logo
  pages, until the title screen. `press` waits for any new button press
  first. Measured: about 12 s from boot to the title with `auto`.
- **Portable by default**, like btgarecomp: `portable.txt` beside the
  program means `user/` beside it; the first run writes it. The profile
  folder is named `gwgrecomp`. Android will use the app's own storage.
- **Command line**: each setting has an option, plus `--set key=value`,
  applied after `config.ini` and not saved (COMMAND_LINE.md).
- **Icon** (original art, `tools/make-icon.py`): `icons/app.res` is linked
  into the Windows exe (`ModernGekko/0008`) and loaded as the window icon
  (`dolphin/0005`, which also sets the X11 icon from `icon.png` beside the
  program and the window class for `icons/gwgrecomp.desktop`).
- **Headless runs** no longer crash on the shader progress bar
  (`dolphin/0004`).
- **Paths**: all new code builds paths with std::filesystem; game folders and
  `GameSettings/RGLE7D.ini` are spelled the same everywhere (Linux is
  case-sensitive). `.gitattributes` keeps patches and shell scripts LF on
  Windows, and the Windows script clones the submodules without CRLF
  conversion (falling back to whitespace-tolerant `git apply` for older
  clones).
- **Release packaging** (2026-12-24, `tools/package.py`): the launcher, game
  program and translated module in one folder, with the default settings
  (`defaults/`, installed at the first start) and `icon.png`; players only
  pick their disc. To do: Android icon sizes from `icons/app-512.png`.

## Hacks (2026-12-14)

- **Gecko codes run natively** (`ModernGekko/0009`): Dolphin's Gecko
  support injects the PowerPC code handler, which the recompiled game never
  runs, so a small engine in the frame hook runs the common code types
  (00-08 writes, 20-2E ifs, 40-4C base address/pointer, E0, E2, F0).
  C0/C2 (PowerPC code) can't be supported; the Gecko registers (8x) and
  jumps (6x) could be added if a code needs them.
- Codes come from `user/Hacks/<id>.txt` in GameHacking.org's .txt format
  (`config/Hacks/RGLE7D.txt` is copied there). Corey64's three codes all
  write MEM2 (ba = 0x92000000): bombs 0x92249D9C, lives 0x92249DBC,
  weapon 0x92249DC0; checked by reading them back in game.
- Selection: `hacks=` in config.ini, `--hack`, `--no-hacks`, and the
  launcher's Hacks page. Online they are off for everyone. (Until 2026-12-29
  the netplay version check counted the ticked ones all the same: a PC with two
  on and a phone with none got "different version", and the public list, which
  shows only one's own version, hid the game. ModernGekko/0095: not counted any
  more; the program, the game's files and the mods are checked apart, so the
  message says which differs, as does the log; a version is "0.1.0 (online-11)",
  up by one when older builds can't play along: `kNetplayFormat`.)
- The launcher now uses portable mode, and Play works without a gamepad in
  this build (keyboard and mouse profiles). To do: an in-game page for
  turning codes on and off while playing (they're applied every frame, so
  the engine already allows it).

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
   IJKL D-pad. Mouse aim (`[Input] scheme=mouse` in config.ini, done
   2026-12-14): player 1 becomes a Wii Remote + Nunchuk, the game's own
   pointer mode, so the mouse is the IR pointer and the game draws its aim
   line to it; left click fires (B), right click/Space bombs (Z), WASD is
   the Nunchuk stick. Tested in a level on Linux. To do: confirm the
   bindings on Windows (DInput key and click names) and with a real pad;
   a real Wii Remote's pointer; a scheme choice in our menus; a remapping
   screen.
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
   - **Done 2026-12-14.** The galaxy has 10 systems: Alpha (open),
     Beta to Kappa (bought with Geoms: 10,000 to 550,000), Lambda (DS).
     The save struct is static data at 0x8027AB70 (`gwgsave.dat` minus
     its 8-byte header: a version word and a check value that is not a
     plain CRC32). Its word at +0x68 (file 0x70, RAM 0x8027ABD8) is the DS
     sync: the galaxy map's status update (0x80087240) matches Lambda by
     its 64-bit name hash (0x679EC7E8 3C14C740 at system record +8) and
     shows it locked while that word is 0. Setting it opens Lambda and it
     plays (planet Roczeroth). `config/GameSettings/RGLE7D.ini` sets it
     with a Dolphin [OnFrame] patch, installed by `make run`; the game
     then saves it like a real sync.
   - Also learned: profile slots are 0xB8 bytes from file 0x1398 (three);
     slot +0x44 (file 0x13DC for slot 0) is the spendable Geoms, file 0x14
     total Geoms, +0xA4 (file 0x143C) a halfword of locked-system bits
     (bit n = system n; buying Beta cleared bit 1). Header 0x0C is total
     score.
   - A ModernGekko mod hook on 0x80087240 did not fire (the hooked chunk
     is only diverted when entered through the dispatcher); Dolphin's
     [OnFrame] patches run on the host every frame and need no hook.
   - Leaderboards go through DWC GameSpy (`gamestats`/`gamestats2` at
     `*.gs.nintendowifi.net`); hook the game's submit/fetch, not the
     protocol.
   - **Leaderboards (2026-12-15).** The save holds 102 high score tables
     at file 0x78 (RAM 0x8027ABE0), 0x30 bytes apart: ten u32 scores
     divided by 25 (a fresh save: 4000 down to 400, shown as 100,000 to
     10,000 with the developers' names), then two flag words. All mapped
     from the code at 0x8005E4E4: a planet (mode 1, or 7 in co-op) uses
     table 2 + the planets of the systems before it + its place in its
     system, from the galaxy data at `*(r13-0x6068)`, so 2-75 are Alpha's
     CLAEIS through the co-op CLAAMA (`leaderboard/src/boards.js`, names
     from the game's text table at 0x9114FB90). Any other mode uses table
     1, which is Retro Evolved (mode 0, seen in a run); mode 5
     (multiplayer) keeps one score at save+0x30 instead. Table 4 being
     Trainer EIS was also checked by hand, by giving each table a different
     top score and opening its High Scores screen. RAM
     0x8027AB74 (file 0x0C) is the last game's score, not the live one,
     and writing it changes nothing. The port's watcher
     (ModernGekko `src/runtime/leaderboard.cpp`) takes the best value in
     each table that isn't one of the made-up ones. Tested end to end
     against `wrangler dev`: a table changed in RAM reached the server, a
     post while it was down was retried, and the bests sent are kept in
     `user/leaderboard.ini`. **Fixed 2026-12-29** (ModernGekko/0097): the
     first real scores on the server read 26,846,263,825. A table's word is
     profile << 30 | score / 25 (0x800862B8, 0x80085DEC), and the profile was
     read as score. Table 0 is the total of a profile's planet bests
     (0x80061220). The server takes the profile out of what older builds send,
     and schema.sql puts right what is there.
6. **Netplay**: btgarecomp's session layer (`tools/netplay/`, namespace
   `mgnet`): lockstep UDP through the host, join codes and public games
   through the matchmaker Worker (`tools/matchmaker/`), UPnP, chat. Dolphin's
   NetPlayClient/Server is no longer used.
   - **Where input is exchanged.** `src/runtime/lockstep.cpp` hooks the
     game's update-all-controllers function (0x80052D30). On entry it hashes
     the four controller objects and the rand seed; on return it sends this
     PC's player's read (probe result, extension type, mode, flag and the
     54/50-byte status, Home masked) and writes every port's object from the
     exchanged reads, as the game's own update would. WPADProbe (0x800E891C)
     is replaced: the update's call for this PC's channel asks the real Wii
     Remote, every other call answers from the exchanged reads, so menus
     that probe channels directly agree on every PC. srand gets a fixed seed.
     Each PC's own controls drive its own port's emulated Wii Remote, so
     rumble and the speaker stay local.
   - **Dual core stays on.** A sync test (`GWG_SYNCTEST=record:<file>` /
     `replay:<file>`) recorded a full planet game (score 6,600) with dual
     core on software Vulkan at about 2 FPS, and replayed it dual core
     headless at full speed: the rand state matched on all 7,936 frames and
     the replay ended on the same 6,600 results screen. The game's state
     only depends on the controller reads, not on CPU/GPU timing.
     Correction (2026-12-18): this Dolphin's default is single core off
     Android and nothing set it, so desktop runs were single core (the
     drone select screen slowed and the sound ran out on a GPU stall). The
     runtime now sets dual core (ModernGekko 0031); two games over
     localhost ran 9,000 sweeps at full speed with no mismatch.
   - **Session.** The host's settings (widescreen, aspect) and its save
     (gwgsave.dat, sent in 1 KiB chunks) go to every player; each PC plays
     from a session Wii root (`user/NetplaySession`) so its own save is not
     changed. Gecko codes are off online. The widescreen camera patch and
     the intro skip (always "auto" online) run at the exchange point; the
     skip's A taps go into this PC's read, so every PC gets them on the same
     sweep (both games leave the intro at sweep 212). The joiner's controls
     move to its own Wii Remote again after each reload of WiimoteNew.ini
     (the boot does one; before, player 2 had a bare Wii Remote: "connect a
     Nunchuk or Classic Controller").
   - **Tested (2026-12-15).** Two games over localhost, dual core, Null
     graphics: lobby, save transfer, Ready/Start, 12,600 read sweeps at
     input delay 1 with scripted input from both players and no state
     mismatch. Not yet: a real network, phones, a public matchmaker (the
     Worker isn't deployed; `MATCHMAKER_URL` / `-PmatchmakerUrl` builds it
     in, `GWG_MATCHMAKER` sets one for a launch).
   - **Lobby and in game (2026-12-15).** The lobby is one player table
     (name, Ready/Waiting, ping, Mute, and the host's Remove), with chat
     under it. In game, **T** opens the chat line (Enter sends, Escape
     closes), **F2** shows the player list (name, host, muted, playing /
     waiting / left / lost, ping, input delay, desync). The list also shows
     itself for 6 s after anyone joins, leaves or is lost, and while the
     game waits on someone ("Waiting for X... dropped in N s", with a /kick
     hint for the host). Chat commands: `/mute`, `/unmute`, `/kick` (by
     number or name), `/help`. The overlay is drawn by Dolphin's OSD (a
     hook after its messages); the game gets no input while the chat line
     is open (and 400 ms after). On Android the in-game menu (Back) has the
     chat and the players. Closing the window or Ctrl+Esc sends
     Leave, so the others see "X left the game" at once rather than
     waiting out the timeout. Savestates and the F-key hotkeys are off
     online (F9 screenshot stays).
   - **In-game menu (2026-12-18).** The controller's Guide (Home) button
     or F10 opens it (`src/runtime/ingame_menu.cpp`, ModernGekko 0030,
     dolphin 0014); + or Guide/F10 closes it, B goes back. Pages: Sound
     (volume, music, effects), Picture (internal resolution, VSync, FPS
     and speed in the title), Controls (help), Quit (press twice), and
     online Netplay (players, state, ping, input delay, desync, the last
     chat lines; Chat opens the chat line, Players toggles the F2 list).
     Changes apply at once and go to config.ini. It reads the player's own
     mapped buttons, so any gamepad or the keyboard works. Alone the game
     waits at its next frame while the menu is open (the frame hook holds
     it and redraws the last picture with the menu; Dolphin's own pause
     can't redraw single core).
     Online the game plays on and this player's input is held back. The
     game never sees Home (it would open the Wii's HOME Menu on one PC),
     and the button that closes the menu is held from the game until it's
     let go: Dolphin's touch overrider gained a locked hold the real
     control can't cancel. Esc is the game's + in the keyboard layout and
     no longer closes the game in a window on Windows. On Android (2026-12-23,
     ModernGekko 0051, dolphin 0031) the phone's Back button opens it and
     goes back in it, rows are a fingertip high and taken by taps (left or
     right of a value's middle: less or more; outside: close), and it leads
     to the touch controls' settings and the chat (Java dialogs), which Back
     opened before. Lifting a finger no longer lets go of controls the menu
     holds: before, it also let Home through to the game (the Wii's HOME
     Menu). `GWG_TEST_MENU=touch|desktop` puts the menu in under automation
     (`tools/automate.sh ... menu_back | menu_tap`).
   - **Public games and codes (2026-12-16).** As btgarecomp: the Netplay
     page has Public game (and a lobby name) for the host and Browse public
     games for joiners (the netplay window lists them, 6 a page, refreshed
     every 15 s; Join joins by code). With a code or the list nobody's
     address is shown: the host's lobby shows the code big, and its own
     addresses only under a closed "Join without a code" fold. The builds
     point at gwg-match / gwg-leaderboard on the wootbeer workers.dev
     account; `tools/deploy-cloudflare.ps1` deploys both. Tested against
     `wrangler dev`: host listed under a cleaned name ("Jösé's Lobby %s 🙂"
     shows as "Jose's Lobby s"), joined from the list, the host's Remove
     button removed the joiner.
   - **Who left, and text one can read (2026-12-29, ModernGekko/0096).** The
     overlay's text was one fixed size: now 3.2% of the screen's height, 4.2%
     on Android (chat in the middle there, clear of the touch sticks). "X left
     the game" / "lost the connection" / waiting is a large notice at the top
     as well as a chat line, and no longer wiped when a wait ends. While the
     game waits for a player its last picture is drawn again
     (menu::RedrawWhileWaiting), so the countdown shows and the menu works;
     quitting during a wait tells the others. The lobby notes who joins and
     leaves, and on wide screens has the chat beside the players at full height.
   - **Version, update check, About (2026-12-16).** `VERSION` (0.1.0) is
     built in (MODERNGEKKO_APP_VERSION; the APK's versionName too), shown
     on the Netplay page, the About page and the lobby window's title, and
     is part of the netplay build check (the session and the public list
     only match the same version). `tools/netplay/update_check.cpp`
     (btgarecomp's, from PaxDino's) asks GitHub once a launch for
     wootbeer/gwgrecomp's latest release and says when a newer one is out.
     Releases need tags `v<VERSION>`.
   - **Launcher look (2026-12-16).** Shared by the desktop launcher, Android
     and the netplay window (settings_ui.cpp `ApplyStyle`, `BeginFrame`):
     the game's colours (neon cyan outlines, green main actions, pink hover,
     yellow headings and gamepad focus) over its blue grid, 20 px text (22
     on Android), everything scaled with the window's height (x1 at 760
     units, up to x3) so a TV at 1080 or 2160 lines gets it bigger, content
     in a centred column at most 1280 units wide for ultrawide. Screenshots
     checked at 1920x1080, 1024x768, 2560x1080 and 800x480.
   - **Security.** Everything from the network is treated as hostile:
     - Names and chat are folded to printable ASCII (`tools/netplay/text.cpp`:
       a strict UTF-8 decoder that drops overlong forms, surrogates and
       invalid bytes; Latin accents, Latin Extended-A and Cyrillic are
       transliterated, smart quotes and dashes mapped, everything else
       (emoji, RTL and zero-width marks, controls) dropped). Chat is at
       most 255 characters, names 12 in the UI and 16 on the wire; names
       are made unique (case-insensitive; "PlayerN" is reserved for port N).
       All text is drawn with "%s", so `%n` and friends are just text.
     - Saves: the host's save is only sent, and a joiner only uses one,
       if it is exactly 5,568 bytes and starts with the word 7, like every
       gwgsave.dat the game writes; a whole-file hash checks the transfer.
     - Reads: every port's read is clamped to what a real Wii Remote,
       Nunchuk or Classic Controller reports (probe result, extension type,
       stick/accelerometer/pointer ranges, unused status bytes zeroed) on
       both sides of the exchange, so a bad read can't push the game into
       states it never sees from real hardware.
     - Spoofing: joiners already sign their packets with a secret random
       id; the host now gives each joiner a random token in its Welcome and
       puts it in every packet to that joiner, which drops host packets
       without it (forged Leave, drop notices, desync hashes, chat). A
       Hello from a known player's address with a new id only takes that
       player's place after the old one has been silent for 3 s.
     - Flooding: at most 6 newcomers per 10 s, removed players banned by id
       and address, 10 chat messages per 30 s, relayed chat capped,
       chat from ports nobody plays on dropped.
   - **Fuzzed (2026-12-15).** A proxy between the two games
     (forwarding both ways, injecting mutated copies of real packets,
     random sizes of garbage, extreme field values, format strings, UTF-8
     junk): 512,622 packets in game and 65,740 in the lobby with no crash
     on either side. Off-path (guessed ids/tokens), 300k in game and 93k in
     the lobby changed nothing: no drop, no desync, no fake chat, and the
     game started and played on in sync. (On-path attackers who see the
     packets can still forge them; there is no encryption.)
7. **Android**: arm64 ModernGekko, DesCore launcher and touch controls.

## Stereoscopic 3D depth (done: layered)

`stereo=` (2026-12-14) sets Dolphin's stereoscopy, and the outputs work
(sbs, vr, tab, anaglyph, passive), but both eyes come out the same.
Findings (2026-12-14, Dolphin's GeometryShaderManager instrumented):
- Every in-game draw uses an orthographic GX projection (`GXSetProjection`
  type 1 from 0x800164F8 / 0x80016908, made by `C_MTXOrtho` 0x800A57F8).
  Only two calls set a perspective one (type 0 at 0x8001BCB8 and
  0x8001C738, with 0x800A575C), and Dolphin offsets the eyes only for
  those. The per-frame code at 0x80016A64 (zoom x lens) builds the
  *position* matrix (`GXLoadPosMtxImm` 0x800C0B6C), not a projection: the
  arena is a flat plane scaled for the zoom.
- All draws have the same z (an offset by z moved every layer by the same
  17 px), so z gives no layers.
- About 10 batches a frame, all matrix 0, with position matrix scales of
  1.0, 1.075 and 0.134. The game streams the whole playfield into a few
  large line and triangle batches: the starfield, grid, enemies and HUD
  aren't separable from the GPU side. The 1.0 and 1.075 classes include
  the bloom composite quads.

So depth has to come from the game: find where it submits each layer's
vertices (starfield, grid, entities and particles, HUD) and give each its
own depth, either a z per vertex with Dolphin offsetting orthographic draws
by z, or a per-layer eye offset. The scene is a flat plane, so the result
is layered 3D (stars behind, arena at the screen, HUD in front), not full
3D. The galaxy map's perspective draws already get Dolphin's real stereo.

Done (2026-12-14) as layered 3D:
- Marker: XF register 0x1017 (unused by the hardware) carries a signed
  depth in hundredths. The runtime's built-in hooks (`stereo_layers` in
  dolphin_runtime.cpp, patch ModernGekko/0013, loaded only when 3D is on)
  write `0x10, 0x00001017, depth` to the gather pipe 0xCC008000 at the entry
  and return of a pass. Dolphin (patch dolphin/0007) flushes on a change
  and offsets orthographic draws by `stereo_depth * depth` per eye
  (w = 1, no convergence). No shader change.
- Passes, found by hooking candidates at a large depth in side by side and
  measuring each region's shift: the render function 0x800169E0 (called
  from 0x8001DEFC) draws everything. Inside it: starfield 0x800181C0
  (512 stars, 2 lines each), the entity pass 0x8005D094 (border, enemies,
  geoms, player, bullets; also run once at 0x80016BA0 for the bloom
  source), the grid as a textured quad composited inline just after it,
  particles after 0x8005CD70, and the HUD 0x8005E964. Most drawing writes
  the FIFO inline (`stfs ..., -0x8000(r3)` with r3 = 0xCC010000), so only
  function boundaries can carry markers.
- Depths: stars 1.00 behind, HUD 0.40 in front, the rest 0.
  `GWG_STEREO_LAYERS=addr:depth,addr=depth` (hex address, hundredths; `:`
  scoped to the call, `=` from the call on) replaces the table, for tuning.
- Patch dolphin/0008: a hook that only observes a call (no replacement)
  used to send the function to the fallback core; it now resumes native
  dispatch at that address.
- Possible: per-star depth from each star's z (offset 8 of its 16-byte
  record) would need a marker per star (about 1000 flushes a frame).

## Native sound output (done, 2026-12-15)

The game's sound (RGLE7D): sound effects are DSP-ADPCM one-shots from the SDK
sample pack (GameAudioDataWii.spt/.spd) at 32 kHz, linear SRC at ratio 1,
sent to main L/R and aux A/B/C (the CPU-side AXFX reverb); the music is two
looping PCM16 voices at 32 kHz (the _Left/_Right .kRAW files, no SRC) on
main L/R only. Stereo mode, no surround, filters, envelopes or Wii Remote
speaker in play. Dolphin's AX HLE already mixes those in C++, so rather than
replace it (risky for no change in sound), the port took over the output:
- dolphin/0009: with AudioCommon::NativeOutput set, AXWii mixes the music
  voices (looping PCM16, no aux sends) into a stem of their own and hands
  effects and music to the callback at output, after the master volume; the
  game's own output is still the sum. SDL3 is built with audio.
- ModernGekko/0014: src/runtime/native_audio.cpp (after ortarecomp's mixer)
  mixes the stems with the volumes, decodes Pro Logic II to 5.1 with
  Dolphin's SurroundDecoder for sound=surround, and pushes to an SDL3 audio
  stream, nudging its rate by up to 2% to stay about 60 ms ahead (drops a
  frame past 250 ms). Dolphin's own backend is set to null meanwhile.
- Checked with SDL's disk driver: music-only output matched the playing
  .kRAW track (Loop4 Classic) at 0.9 correlation on both channels; 5.1 has
  sound in the front, centre and rears.
- 2026-12-17, crackling on Windows (ModernGekko/0029): the game ran at 75-
  90% speed because the recompiled CPU spun flat out in the Wii SDK's idle
  loop (SelectThread at 0x800A0F34: interrupts on, `while (RunQueueBits ==
  0);`), 55-60% of all dispatches on the title screen. Dolphin's JIT skips
  such loops; here MAIN_STATICRECOMP_IDLE_PC names it, and the speed is
  100% (also two netplay games on one PC, 7,200 sweeps in step). The output
  now keeps its own queue (80 ms) that the device pulls from (SDL get
  callback); when it runs dry the last frame is held and faded, as Dolphin's
  mixer does, instead of silence (each gap was a click), and peaks past 0.8
  are bent with tanh rather than clipped. It logs how often it ran dry.
  The window title shows the speed. MAIN_FAST_DISC_SPEED is on: the black
  screen before the safety screen went from ~18 s to ~6 s (emulated DVD
  seeks).
Possible next steps: a native AX voice mixer (the full replacement), output
device choice, headphone virtual surround.

## Steam Deck setup (done, 2026-12-15)

- `tools/steamdeck.sh <disc>` (Desktop Mode): builds in an Ubuntu 24.04
  distrobox with CI's packages, `make tools`, `make extract`, `make
  recompile`, writes launch scripts in `build/steamdeck/` (the game with
  `--fullscreen`, and the launcher), `.desktop` files with our icon, and
  calls `steamos-add-to-steam` for both. The build links only libraries
  SteamOS ships (ALSA, Pulse, X11/XInput/XRandR, Wayland, xkbcommon, udev,
  BlueZ, bz2/lzma/zstd) and needs glibc 2.38; if `ldd` finds anything
  missing, the launch script runs through the distrobox instead.
- Controls (MG/0015): with no controller chosen, the runner maps the first
  SDL gamepad together with the keyboard, so Steam Input's pad works on the
  first run. The launcher's menus take gamepad navigation. The netplay
  lobby's window title uses the game's title.
- 16:10 stays 16:9 with bars: filling 16:10 cuts off the right of the HUD,
  which keeps its 16:9 places (tested on a 1280x800 screen, reverted).
- Tested here with a stub distrobox: the script runs end to end, and both
  launch scripts start. Not yet tried on a real Deck.

## Crash reports (2026-12-19)
ModernGekko patch 0034 (tools/crash_report.cpp, after btgarecomp's crash
handler). The runner copies all its output to `log.txt` in the user folder
(`log-previous.txt` for the run before). On a crash (CPU exception,
std::terminate, abort, a CRT invalid parameter, or a fatal error caught in
main) it writes `crash-logs/crash-<UTC date>-<time>.txt`, copies it to
`crash_log.txt`, and on Windows writes a `.dmp` minidump beside it; the newest
ten are kept. The report: version, time, exception, fault address as
module+offset (with function and line from the .pdb on Windows, dladdr names
on Linux), thread name, host call stack, the game's PowerPC state found
through the host registers (pc, lr, ctr, cr, msr, r0-r31, a back-chain walk
of the guest stack), the guest address of a faulting access, and the last 80
lines printed. Windows builds now compile with /Z7 and link moderngekko-run
with /DEBUG:FULL /OPT:REF /OPT:ICF, so moderngekko-run.pdb sits beside the exe
(the game module is built separately and is not rebuilt). Tested on Linux by
raising SIGILL in a running game; the Windows path is checked with a cross
compiler only.

## Crash on closing the window (fixed 2026-12-20)
The first crash report (resolved with tools/resolve-crash.ps1) showed it:
clicking X shut the game down, then ~PlatformWin32 destroyed the window
after Dolphin's config was gone; DestroyWindow sends WM_KILLFOCUS, whose
handler calls Config::SetCurrent(MAIN_EMULATION_SPEED) -> access violation
in Config::Layer::Set. Dolphin patch 0016: the destructor detaches the
window (GWLP_USERDATA = 0) before destroying it, and WndProc hands every
message to DefWindowProc when no platform is attached.
The same session confirmed the Drone Select slowdown is gone with the new
module (100% speed for ~2.75 h after boot).

## Window position, program names (2026-12-20)
- Dolphin patch 0017: the Win32 window is fitted into the monitor's work
  area when created (shrunk with its shape if larger, centred, or a saved
  position moved inside), so it no longer opens under the taskbar.
- Windows program names: gwgrecomp.exe (launcher), gwgrecomp-game.exe (game),
  gwgrecomp.log (launcher log), via build-windows.ps1's CMake options. MG
  patch 0035 makes moderngekko-port start the game under the built name
  (MODERNGEKKO_RUNNER_FILENAME). The module has no imports from the exe, so it
  keeps working without a rebuild. Linux names are unchanged.
- Drone Select: with the Null video backend on Linux it runs at full speed
  (60 XFB copies/s), so the game code and the recompiled module keep up; no
  blocking EFB reads, no EFB copies to RAM, ~21 EFB copies per frame (as on
  the galaxy screen). The Windows slowdown is on the video side or in the
  module's build there; next step is checking msvc-retries.txt.

## Quick close, module build report (2026-12-20)
- Closing took ~3 s: the power-button tap lets the game shut itself down
  (~1.6 s), then Core shutdown and process exit (~1.5 s). Dolphin patch 0018
  adds Platform::OnClosing (Win32 hides the window) and
  PlatformInput::SetClosingHook; MG patch 0036 mutes the sound there. The
  graceful shutdown still runs, out of sight.
- MG patch 0036 also prints `module build:` lines at startup from the
  module's module-build/msvc-retries.txt, and warns when some game code was
  built with less optimisation (incl. without /d2OptimizeHugeFunctions,
  which build-windows.ps1 now warns about too).
- Drone Select on Linux, per frame vs the galaxy screen: ~61 vs ~53 draws,
  ~480 KB vertex data both, 6 texture uploads both, no EFB peeks, no
  blocking GPU requests; full speed with the Null backend. So the Windows
  slowdown should come from the Windows module build (chunk_0019, where
  func_80053A00, the hottest Drone Select function, lives).

## Disc reads (2026-12-20)
- The Windows module was fine: every cl.exe retry ended at full optimisation
  (chunk_0019 not among them).
- Boot and Drone Select share the signature (slowest second 15-20%). The game
  streams music (e.g. "GWG Misson Select Screen_Left.kRAW") with ~8 file
  reads a second, and DirectoryBlob opened the file for every read; on
  Windows an open costs far more (Defender scans files on open).
- Dolphin patch 0019: DirectoryBlobReader keeps the last 8 files open
  (ReadFromFile), and DVDThread times reads (host time, slowest, CPU wait):
  DVD::TakeReadStats(). MG patch 0037 prints a `disc:` line after the
  performance line when speed < 95% or the game waited >= 100 ms.
  On Linux: ~2 DVD reads a second at Drone Select, 0.1 ms each.

## Slow-spot profiler (2026-12-20)

Drone Select runs at about 65% speed on the owner's Windows PC (RX 5700 XT,
Vulkan), and nothing measured on Linux reproduces it: the module is fully
optimised, disc reads cost nothing, and the draw, texture and EFB-copy counts
match the screens that run at full speed. To measure on the machine itself,
`src/runtime/profiler.cpp` (ModernGekko patch 0038) runs when a 10 s window
averages under 90% speed (never the boot's window; up to 6 times a session,
30 s apart). For 3 s it suspends the CPU and video threads about once a
millisecond, records the host instruction address and, for the CPU thread,
the game's pc and lr from its CPU state. Then it writes `profile:` lines to the
log: every thread's CPU use over the window (driver threads included), each
sampled thread's time by module and by function (names from the .pdb), and the
game addresses where the CPU thread spent its time. Windows only; a no-op
elsewhere.

### What the profiler found (2026-12-20)

The slow part is the animation after picking a drone (lines sweeping with
the camera), not Drone Select itself. It reproduces on Linux with
`--graphics Null`: about a third of full speed for a few seconds. Dolphin's
own JIT (`MODERNGEKKO_STATICRECOMP=0`) runs the same seconds at full speed. The
game's CPU is nearly fully busy there, and the line drawing calls tiny game
functions per vertex (the GX FIFO writers at 80052dc0/80052dd0, the game's
`floor` at 800d3420), each in another chunk: 13 million dispatches a second
against 2.4 million elsewhere. The CPU thread's time: the exact float
helpers about a third, the game code itself a third, the graphics FIFO 12%,
the dispatcher 10%, mod-hook checks 4%.

Fixed so far:
- Mod-hook checks run only when there are mods (dolphin_runtime, MG 0039).
- `CPUManager::m_state`, read on every dispatch, sat on the cache line the
  GPU thread writes the command processor registers to (System lays them out
  next to each other): its own line now (dolphin 0020).
- Windows: the module was built `/fp:strict`, and MSVC's C library made
  `isnan`/`isinf`/`signbit`/`fma` calls into ucrtbase (11% of the profile).
  Now `/fp:precise` (the same assumptions as the Linux clang build) and
  `GXRuntime/include/core/host_math.h`: bit tests and the FMA3 instruction,
  checked exact against the C library over 20 million inputs. `ldexp` in the
  quantised loads and stores is an exact power-of-two multiply everywhere.
  `|gxruntime=2` in the module identity rebuilds old modules.

Second round (after the Windows log with the clang-built module: the morph
at 35-41%, the CPU thread full, StaticRecompCore::Run 9%, ucrtbase `fma` 4%):
- Clang on Windows still called ucrtbase for `fma`, `trunc`, `floor`, `ceil`;
  `host_math.h` now covers it too (exact `trunc`/`floor`/`ceil` added).
- Float fast paths (`GXRuntime/include/core/cpu_float_inline.h`): `fadds`,
  `fsubs`, `fmuls`, `fadd`, `fsub`, `fmul`, the `fmadd` family, `frsp` and
  `fcmp` do their work in the chunk when every operand and the result are
  finite, else call the exact helper. Checked bit-for-bit (result, both PS
  lanes, every FPSCR bit) against the helpers over 20 million random cases
  with NaNs, infinities, denormals and NI mode. Not with MSVC (compile time).
- Direct calls between chunks (lib-patches/DolRecomp, the first DolRecomp
  patch; DolRecomp had the code but nothing passed it the chunk table). A
  `bl` into another chunk calls that chunk's function and resumes inline when
  it returns to the next instruction. The chassis allows it per chunk
  (verified against SMC, no host-call hooks, no forced fallback; not with rel
  modules, the lockstep verifier or the dispatch trace) through new
  CPUState fields: CPU ABI 5. Bounded by the cycle budget, a call depth of 24
  and 256 KB of host stack.
- Result on Linux (Null graphics): the morph's slowest second 31-40% over
  several runs, against ~32% before: within this VM's run-to-run noise. On
  Windows the profile had the dispatcher (9%) and ucrtbase `fma` (4%) on top,
  which these remove; not yet measured there. The module build went from 7
  to 12 minutes on the 4-core Linux VM (gcc).

What it showed: dispatch was not the main cost. The JIT runs the whole morph
in about 0.9 CPU-seconds; the recompiled code needs about 2.5, and even in
normal play its CPU thread is ~65% busy where the JIT's is ~30%. In the huge
chunk functions GCC and Clang stop inlining even `static inline` helpers
(`write_be32`, the float fast paths, the FP-available check become calls).
Forcing them inline (always_inline) gained only ~3 points and made the module
build 70% longer, so it was left out. Real gains now need code generation
that keeps guest registers in host registers across a block (the JIT's main
advantage), which is a larger DolRecomp project.

## Wishlist

- Custom music: done (2026-12-24), `src/runtime/custom_music.cpp`. The game's
  own stream goes on; the port's mixer swaps what is heard in the music stem.
  A `.kRAW` file is an 8-byte header, then the sound in 32 KiB blocks, one
  every half second. At boot the game reads the head of every track from
  offset 0; a track that really starts is read from offset 8, a few
  milliseconds before its voice comes on. The music voices' volume
  (`NativeOutput::g_music_level`) carries the game's fades and pauses over.

## Drone Select morph, what it really costs (2026-12-21)

- Measured with real drawing, the morph calls the game's sine/cosine pair
  about 83,000 times a frame (4.1 million in 10 s on the slow test VM). The
  Null graphics backend makes the game skip most of that work, so speed tests
  of the morph must draw: earlier Null-backend comparisons measured the wrong
  thing.
- The sine/cosine cache hits about 96% of calls. With real drawing the costs
  on Linux were the morph loop (func_80059200, ~24%), sine/cosine (~13-17%),
  the grid physics (func_80056A00) and the float helpers (~10%).
- dolphin/0026: inline fast paths for fdivs/fdiv, fctiwz and the paired-single
  add/sub/div/mul/muls0/muls1/sum0/sum1, exact whenever the results are
  finite (44 million random and edge-case operations matched the helpers bit
  for bit under gcc and clang); counters for the natives, read by the runtime
  (ModernGekko/0046) into a `natives:` log line every 10 s; the Windows module
  link writes a .pdb (public names only) so the profiler names game code by
  function (`game code 80059200..+800`).
- Next: the morph loop's per-instruction bookkeeping (code generator), and a
  leaner sine/cosine hit path.
- Windows log for 816ce62: the morph's slowest seconds 80-88% (were 64-66%).
  The sine/cosine cache answered 96% in the first morph but 36-66% in later
  ones; dolphin/0027 makes it 16K entries (ModernGekko/0047: cache key 9).
  Linux, two morphs: 98% and 97%.

2026-12-23: the 16K table changed nothing on Windows (41-45% from the
cache on later morphs), so the misses were the key, not the size. The key
held the whole fpscr and cr, and the same input came back with different
leftovers from the game's earlier compares (cr0/cr1, the float result-class
bits), which the routine overwrites before reading. The key now holds only
what the routine reads; a hit restores cr0/cr1 and keeps cr2-cr7. Checked
against the plain recompiled code with cr and those fpscr bits randomised
between the first and second call of each input: 1.2M sin/cos, all match
(a deliberately wrong restore fails at once). Linux: 92% from the cache on
the morph. Also: the Windows controller battery level is read every 5 s
instead of on every input update (a slow Windows call on the emulated CPU's
thread), the game gets 3 s to answer the power button on close, and the
closing steps are timed in the log with a 10 s watchdog.

Windows on that build (f8519b4): 92% from the cache on the first morph, 65%
on later ones, slowest seconds 90/75/71%; closing took 201 ms. The key was
still wrong: it held all of XER, and the routine sets XER[CA] but never
reads it, so whatever the game added last made known inputs look new. With
only XER[SO] in the key, a Linux morph of 4,113,400 calls worked out 338
values (340,548 on Windows before, for the same number of calls). So a morph
has a few hundred inputs, not thousands. Entries are now one 64-byte cache
line, two a slot. Checked against the plain recompiled code with cr, XER and
the overwritten fpscr bits randomised between calls, gcc and clang, and with
a 16-entry table to force evictions: all match. Later morphs on Windows are
still to be confirmed; what is left after this is the morph loop (80059200)
and the grid physics (80056A00).

Windows on 2d993d2: slowest seconds 83/82/86-89%, still 2.0M of 10.1M and
3.4M of 10.7M sin/cos worked out in the bad stretches. The "few hundred
inputs" above held only for the galaxy tested on Linux; caching sin/cos has
gone as far as it can. So the morph's whole row loop is now native
(dolphin/0030, `gx_native_grid_row`; DolRecomp/0004 recognises the loop
80059780..80059A10 by a hash of its 165 words and asks for the same per-chunk
permission as a direct call for every chunk it stands in for). A cell needs 12
sin/cos and 9 blends for its four corners, and neighbours share corners, so
each point is worked out once. The routine is built twice, with and without
the processor's fused multiply-add. 2,500 ns a cell before, 340-500 after (on
the Linux VM). Checked against the plain recompiled code (registers, both PS
lanes, cr, xer, fpscr, stack, cycles and every word sent to the GPU) over
hundreds of thousands of random cells, gcc and clang: all match; a one-cycle
error fails at once. The `natives:` log line counts the cells. In a real morph on
Linux 337,015 cells went through it, none handed back, the picture is the
same, and the loop with its sin/cos took 356 profiler samples instead of 908.
Next if it is still slow: the grid physics (80056A00, 24% of the game's thread
over the same 30 s).

Also dolphin/0030: the Windows window now tells the emulator when it loses
focus, so keys and pads are ignored while another window is in use (Dolphin's
"background input" is off). Not yet tested on Windows.

2026-12-23, netplay again on this build: two games over localhost through the
real lobby, scripted input from both: 3,600 read sweeps at full speed, no
mismatch (`GWG_FAKE_DESYNC` on one of them is reported by both).

Windows on 62488c5: Drone Select is fixed. Three 10 s stretches with the
morph in them (337,009, 680,766 and 343,754 cells, none handed back) all ran
at 100%, slowest second 100% (82-83% on 2d993d2), and no slow-second profile
was logged. Closing took 202 ms. The grid physics can stay as it is on this
PC; it is the next target if a slower machine (Steam Deck, phones) needs it.
The window focus fix works there too.

The start's dip (slowest second 64-69%, sound "ran out" about 90 times) is the
game loading: its thread is flat out for the first 1.4 s on Linux, spread over
many routines, and it sends only silence for over 12 s, so nobody hears it.
ModernGekko/0052 counts dropouts from the first audible sound only, and the
first performance line says the game was starting up.

PC and Android in one netplay game (2026-12-24). Found by running the game's
recompiled code as ARM (NDK clang, qemu-aarch64) and x86 on the same inputs:
- The sync check hashed with Common::GetHash64, a CRC with one polynomial on
  x86 and another on ARM: every PC/phone game would have reported a desync.
  Now FNV (ModernGekko/0053); the match number is netplay-9, so older builds
  can't join.
- dolphin/0032: on ARM -(a*c+b) became fnmadd (the other sign for an exact
  zero); (f32) just under 2^-126 flushed before rounding, x86 after; and clang
  19 (NDK, and x86 too, so the Windows build) turned integer zero tests on a
  double's bits into float compares, wrong for denormals while NI flushes them.
- After: 7.9M operations over special values, all rounding modes, NI on and
  off: gcc, clang 18, clang 19 on x86 and ARM all agree, except ARM double
  fmadd results that round up to 2^-1022 with NI on (left: far below anything
  the game's numbers reach). 120,000 random stretches of the game (state,
  memory, fpscr, cycles): 0 differ (2 of 60,000 before, plus knock-ons). The
  module descriptors, so the build check, are the same.
- The native routines (grid row, sin/cos, floor) run as ARM match the recompiled
  code there too: 40,000 grid cells, 300,000 calls of each of the others.
- Not tried yet: a real phone against a real PC.

All settings in the in-game menu (2026-12-24, ModernGekko/0054,
dolphin/0033). The menu had 6 of the launcher's settings; now it is built from
the launcher's own table (tools/settings_ui.cpp, InstallGameMenu), so a new
setting appears in both. A setting read only at the start is wrapped in
AtStart() there. The menu applies changes 250 ms after the last one; alone,
FrameHold also checks Dolphin's config so they show behind the open menu. The
first 10 seconds say how to open it. Also:
- fullscreen=true did nothing on Windows (a TODO in Dolphin's window code).
- `build-windows.ps1 launch` could start an old module (the first folder, not
  active-module.txt).
- Linux and Android: the slow-game profiler could end the program: a sampling
  signal arriving after its handler was removed met the default action.
Checked on Linux with software Vulkan: each kind of setting, 16:9, 21:9 and
4:3 windows, touch rows, 3D, and online with one player changing settings.
Not yet run on Windows (its window code is only compile-checked) or a phone.

Less CPU for the game's thread (2026-12-24, ModernGekko/0067, dolphin/0039):
- The module is built with a shipped clang profile (instrumented runs: title,
  Drone Select, its morph, menus, levels 4 and 9). Game thread, ms a frame,
  clang without / with it: title 10.75-11.7 / 8.6-9.7, level 4 15.8-17.7 /
  13.4-14.2, level 9 18.7 / 14.9. Same build time. It has to be the binary form
  (clang refuses the text one) and from the oldest clang in use, 18: newer ones
  read it, older ones build without it.
- Data-cache flushes (the game's vertex data, 32 bytes at a time) looked for code
  to retire on every line: 7.5% of the thread, now 2%.
- Checked: a player on the old GCC module and one on this one stay in step
  online over 1800 controller reads. Not measured on a phone or on Windows.
- Left: the grid's physics (0x80056A00), about 17% of the thread in play.

Save states, screenshots, save files, vibration, Add to Steam (2026-12-24,
ModernGekko/0069, dolphin/0040):
- src/runtime/save_states.cpp, the menu's Save state / Load state pages, F5, F8,
  F9 (PlatformInput keys on X11, Wayland and Windows). The emulator's leftover
  hotkeys are gone; on Windows, Space (the Bomb key) also ran the game at 2x,
  and the File menu could load a state or pause during online play.
- Leaderboards: a score made with hacks stayed in the save and the next clean run
  sent it. Now noted in leaderboard.ini (helpedN) against what the save file held
  at the start, also after a save state. Someone who joined an online game sent
  the host's bests as their own; joiners send nothing now.
- tools/steam_shortcut.cpp from our Worms Armageddon port. Checked against a made
  up Steam folder only, not a real Steam.

Restart, texture packs, Android logs (2026-12-24, ModernGekko/0070,
dolphin/0041):
- Restart the game in the menu: run_again.cpp on a PC; on Android
  RelaunchActivity, which waits for the game's process to end (from ortarecomp).
- Texture packs: Dolphin's custom textures, any folder in user/Textures. Checked
  with the game's own textures dumped, recoloured and loaded back.
- Android: Share log and the offer after a crash (from ortarecomp). Builds; not
  tried on a phone.

Leaderboards in the launcher, players on one PC, curved screen and LCD grid, two
codes (2026-12-24, ModernGekko/0071):
- tools/leaderboard_view.cpp: the Online page's boards, from the Worker's GET
  API; checked against the Worker's own code on Node, with the server gone and a
  name of odd characters.
- The launcher could set only one gamepad, and a game started without a profile
  used only the first too. The Controls page now has a row per player. Checked:
  Versus with player 1 on one device and player 2 on the keyboard.
- All Galaxies Open clears bits 1-8 of the halfword at slot +0xA4 when it is the
  new profile's high byte 0xA9 (bits 11, 13 and 15 are left as they are: not
  known what they mean); Plenty of Geoms holds slot +0x44 at 999,999. Both seen on the
  galaxy map with a new profile.
- InstallDefaults adds codes the player's list lacks.

FPS counter, sticks, switching away (2026-12-24, ModernGekko/0072, dolphin/0042):
- button_map.cpp: Dolphin's own "Dead Zone" setting on both sticks, Swap sticks
  over the player's mapping, LostGamepad() (missing at two looks in a row).
- ingame_menu.cpp Poll: opens the menu when a gamepad goes away, and by
  `background` when the window loses focus.
- Checked with SDL's virtual gamepad, attached from gdb to the running game: a 27%
  push reads -0.21 in the game's controller data, 0 with a 30% dead zone; a full
  push reads -1 with both. Not tried with a real gamepad.

Headphones, save backups (2026-12-24, ModernGekko/0073):
- headphones.cpp: the Pro Logic II decoder's five channels through Brown and
  Duda's structural head model (delay and one-pole shadow per ear). Measured with
  the real decoder: noise on the left reaches the right ear 0.28 ms later and
  11 dB down; the middle is 2 dB under plain stereo; in a level the loudness is
  within 1 dB of stereo. 0.1% of a core.
- tools/save_backup.cpp: Keep() at each start (moderngekko_run.cpp), List() and
  Use() for the Gameplay page. A save is 5,568 bytes and starts with 7; anything
  else is refused. A Wii's exported data.bin (encrypted) isn't read.

Random input and damaged files (2026-12-25, ModernGekko/0074, dolphin/0043):
- A build with AddressSanitizer (`-O1 -g1 -fsanitize=address
  -D_GLIBCXX_ASSERTIONS`, run with `ASAN_OPTIONS=handle_segv=0:
  allow_user_segv_handler=1:detect_leaks=0:detect_stack_use_after_return=0`),
  given random clicks and keys: launcher, game, menu and its settings, restart,
  lobby, closing at nine awkward moments. No errors in the port's code there.
- A two-player game through a relay adding damaged packets: no crash.
- Found with damaged files and a full disk, and fixed: one bad line in
  config.ini kept the launcher from opening; config.ini was emptied before it
  was written; a damaged save state could end the game (sizes in the file were
  trusted; states now carry a CRC in the header's unused bytes, 0 in older
  ones); a state that didn't fit on the disk replaced the good one.
- SDL's Linux message box reads past the end on text that isn't UTF-8; none of
  ours is now.
- save_backup.cpp reads a Wii's data.bin. Tested on ones Dolphin's code wrote,
  not one from a real Wii.

More than 60 fps, the menu's box, faster starts (2026-12-25, ModernGekko/0075, dolphin/0044):
- VideoCommon/SmoothMotion.cpp: records each frame's GX commands (display lists
  flattened, without the draw-done and token signals), matches its draws and
  their elements with the last frame's, and replays them after the frame's XFB copy
  with positions, colours, texture coordinates, matrices and projection part
  of the way. No signals to the game and no writes to its memory while
  replaying. The game draws its next frame before the last is on the screen,
  so the pictures wait in a queue by frame (s_ready).
- Replayed at 100%, the picture equals the game's own exactly (0 pixels differ) in play, drone
  select and the title. The menus draw on top of a copy of the last frame (light
  trails): Carried keeps and restores those copies, and marks the larger
  textures Dolphin builds out of them.
- Pacing measured with the game's clock slowed 25 to 50 times (software
  rendering): 90, 120 and 144 within a few percent of even. Not measured on a real graphics chip.
- ingame_menu.cpp: one width while it's open; the height glides.
- Starts: the game's files were hashed twice at each one (350 MB): the hash is
  kept in game/<id>/files.sha256 with the files' names, sizes and times. The
  ubershaders compile while the game runs once a start knows the last run's
  shaders. The game's loading runs unthrottled up to its first screen. From 14.7 s
  to 1.1 s until the game runs here.
- A second look (ModernGekko/0076, dolphin/0045): one bad spell of 2 s cut the
  extra pictures for a quarter of an hour (now 10 s, longer only if it happens
  again right after); waiting for vsync counted as being late; pictures a whole
  step behind are left out instead of all coming late; matching two very
  different frames has a limit in all, not for each draw; nothing extra is
  drawn while a start runs unthrottled; the PC's screens are looked up at the
  start, not first when the setting changes in the game; a phone's screen goes
  back to 60, and never to a 30 or 48 Hz mode.
- Frame rates above 60 in the owner's first test: the counter stayed at 60
  (ModernGekko/0077, dolphin/0046). Being late was the sign of a slow PC, and
  after any short stop the game's clock is late at full speed; now it's three
  seconds in a row below 95% speed. Measured at full speed with the Null
  renderer (needs `bSupportsCopyToVram = true` there for a test: without it no
  pictures in between are made, which an earlier netplay test missed): 144
  gives about 140 a second, 240 about 238, and two players stay in step.
  The counter, the title and the log's performance line count all pictures; the
  log says what was chosen and what the screen allows.
- Start + Select opens the in-game menu.
- Slow with many particles (ModernGekko/0078, dolphin/0047): the owner's
  profile showed the video thread in SmoothMotion's matching. It compared
  each element with a wide band of the last frame's: up to 20 ms a frame. The
  game keeps its lists in order, so both are walked together now, looking
  around only where they stop agreeing. On 1350 recorded lists: 99.9% of the
  same pairs, at most 1.0 ms (16.6 before). With 40,000 elements the whole step
  takes 3.4 ms at most here.
- The Linux profiler read the game's state after it was freed when closing
  during a report.
- Glow (ModernGekko/0079): too strong for the owner. The added light is now
  0.18 / 0.38 / 0.7 (was 0.5 / 1.0 / 1.7), so High is under the old Medium.
  The picture shader's file has its hash in its name: with two names in turn,
  two changes between frames kept the old one.
- The Linux package: bzip2, liblzma and zstd are built in (Fedora has no
  libbz2.so.1.0), libbluetooth goes along in lib/, and package.py stops at any
  library that isn't on every desktop. Checked in clean Fedora 42, Debian 13 and Arch
  containers.
- Names and paths (ModernGekko/0087): the Windows programs run with UTF-8 as
  their code page (tools/windows.manifest). Before, some code read a name as UTF-8
  and some in the PC's own code page, so a folder with letters outside plain
  English could fail. `default-game.txt` holds a path relative to the program
  when the game is beside it, with `/`: the unpacked folder can be moved, also
  between Windows and Linux. CI's self-test and packing run in folders with
  accents and Chinese letters.
- Dips at 144 pictures a second in Retro Evolved and the menus (dolphin/0056,
  ModernGekko/0088): the owner's log had the game at 60 but 119 to 133 pictures on
  the screen, with neither thread busy. An in-between picture no longer waits
  for room in the screen's queue (it held up the game's next frame): it is tried
  again until the next is due. With a pretend 143 Hz screen the wait went from
  370-530 to 95-230 ms in 10 s; with a 144 Hz one nothing changes, so that is not
  all of it. Leaving pictures out whenever the graphics card was behind was tried
  too: far fewer got on the screen, so it isn't done. The log now says how busy
  the graphics card is, how many were left out, and the picture settings.
- The cause, found from the next log (dolphin/0057, ModernGekko/0089): the card was
  23% busy, yet the video thread waited 30-43% of the time. A driver may hand out
  a screen picture that is still being shown; the GPU then holds everything drawn
  after it until the next refresh, and with two "frames" (pictures) under way the
  video thread waited for that, and the game for the video thread. A pretend
  screen that does this gave the log's own numbers (38% waiting, 233 left out in
  10 s). Now a screen picture is only drawn on once it is free, four are under way,
  and the game's own frame doesn't wait either: 0% waiting. The rest were left out
  because each frame coming over 4 ms late moved the pictures' times: they now
  keep a steady distance from the game's clock. Together, on a pretend 90 Hz
  screen: 900 of 900 shown in 10 s (460 before). Not for Android yet.
- On the user's PC that made it 100% speed throughout, but still about 123 of 144
  a second: 205 left out in 10 s, with 3 pictures in the screen's queue. Likely,
  not proven: that is just enough, and any that stays longer costs another its
  turn. dolphin/0058 asks for one more above 60, and the log now says how many of
  those left out the screen refused (the others came too late).
- The next log: still 123 a second, and the screen had refused every one of those
  left out, with 4 in its queue as well. So it takes about 120, whatever it says:
  the rate was that of the fastest screen connected, not the window's, and a
  variable rate or a limit in the driver's settings would do the same.
  dolphin/0059 and ModernGekko/0091: on Windows the window's own screen counts
  (and is in the log), and a screen that keeps refusing pictures gets as many as
  it takes, evenly (exactly two a frame at about 120), all being tried again
  after a minute, then less and less often.
- The next log: a steady 120, none left out, 100% speed. (A slow second reported at
  the very end was the game's own shutdown, waiting; no report then any more.)
- Left: the grid's physics (0x80056A00) and the particles (0x8005C200), about 40%
  of the game's thread in the busiest seconds.

## The app without the game's code (2026-12-27)

No module: Dolphin's JIT (JitArm64 on phones, Jit64 on x86) translates the game's
code on the device as it is first run. `--allow-interpreter` tries it on the
desktop; Android does it by itself when the app has no module.

- **Speed**, game thread per frame on x86, Null graphics: 2.5-3.6 ms against 5.6-8.6
  for the module, the same scenes. Not measured on ARM.
- **Hooks** (netplay, 3D): the JIT's blocks call them directly (dolphin
  JitTranslation), so they cost no more than without. Following the module's way
  (unlinked blocks) was four times slower.
- **Stalls**: `config/CodeAddresses/RGLE7D.bin` has where 13,698 pieces begin (address,
  and a hash of the quantization registers for the 5% made for their values; no
  code). FrameHook translates them for up to 3 ms a frame from the start. A cold
  start and a game, no list: 2,957 pieces when needed after the first 10 s, at most
  15.8 ms in one frame. With it: 251, at most 3.3 ms.
- **The black screen at the start**: 6 of 82 starts without a module hung, none of 81 with
  one. The game parks the graphics chip at a breakpoint between frames and waits
  for tokens that go up by exactly one a refresh. The "breakpoint reached" flag
  is the GPU thread's and stayed on after the CPU had set the next one, so the
  handler could run twice for one; a frame went early, two tokens came in one
  refresh, and both game threads slept for good. CommandProcessor now takes the flag
  only while the read pointer is at the current breakpoint. 244 starts since,
  none hung. The race was there with a module too, only never seen.
- **Hooks ran twice with a module**: the core's loop and the module's own dispatcher both
  called each. Netplay exchanged 120 times a second, not the 60 its input delay is
  worked out for. Once called once, two players differed at the first check: the
  game's own update leaves last frame's buttons differently for the local player
  and the others, which the second exchange had covered up. lockstep keeps every
  port's state itself now.
- **In step**: recorded games replayed without a module gave the same random numbers
  throughout (94 of 94 samples), and two players stay in step with a module on
  one side, or on neither. So the match number (netplay-10) no longer asks for the
  same module. JitArm64 (the ARM runner under qemu-aarch64) gave the
  same random numbers as the x86 recordings on every one of 4,609 frames of two games.
- **Testing ARM that way**: build the ARM runner with `-DUSE_SYSTEM_ICONV=OFF`, as Android is.
  A cross toolchain's glibc has no Shift-JIS table, every file name on the disc then came out
  empty, the disc was laid out differently, and a save state made on x86 read music where
  it wanted a level: it looked like an ARM desync. Plain ASCII names now skip iconv
  (dolphin/0055), which also covers Linux systems that ship that table separately.

## The PC versions without the game's code (2026-12-29)

As on Android, the desktop programs now translate the game's code from the player's disc
as it runs, and the packages for players hold nothing of the game. A module compiled
ahead is only used when asked for (`--module`, `USE_MODULE=1`, `-UseModule`).

- **Speed**, the game's thread per frame, x86, Null graphics, seven scenes: 1.9-2.8 ms
  against 4.0-6.2 for the module.
- **Checks here**: 106 cold starts, none hung; a minute of random play at full speed; two
  players online without modules in step; hacks and save states; the Linux package from
  unpacking to playing, in a folder with accents, Chinese letters and spaces in its name.
- **Crash reports**: a jump to a bad address left none at all, with a module either
  (backtrace() reads the code there, and crashed in turn), and the game's thread had 8 KB
  of stack for the handler. Fixed (dolphin/0064). On Windows a crash in or below
  generated code can't be unwound to the usual handler: a vectored one takes it. Reports
  have the game's registers and call stack without a module too.
- **CI** runs a tiny program of our own through the translator on Windows and Linux
  (tests/translate_test.py: sums, floating point, calls, a hardware read that has to
  fault first), and a crash below generated code, which has to leave a report.
