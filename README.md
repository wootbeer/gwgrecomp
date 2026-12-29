# Geometry Wars: Galaxies (Wii) Recompiled and Port

A native PC port of Geometry Wars: Galaxies (Wii), made by statically
recompiling the game with [DolRecomp](https://github.com/ExpansionPak/DolRecomp)
and running it on [ModernGekko](https://github.com/ExpansionPak/ModernGekko),
a runtime built on [Dolphin](https://dolphin-emu.org/).

Unofficial, and not affiliated with the rights holders. **No game data is
included.** You need your own dump of the game to build or play this.

Status: early work. Plays on Windows and Linux (built from source); the Android app plays on a Retroid Pocket 6 and has seen no other device yet. See [PLAN.md](PLAN.md).

## Planned features
- Windows, Linux and Steam Deck (one-script setup, adds itself to Steam); Android in testing. Nothing of the game is in any of them: its code is translated on your device as you play, from your own disc
- Bloom/glow and anti-aliasing matching the console, plus higher resolutions and widescreen
- Picture options: MSAA/SSAA, FXAA, anisotropic and forced texture filtering, upscaling filters, VSync, a smooth neon glow, sharpening, scanlines, a curved screen, an LCD grid, color correction and a CRT look, with one-press looks (done)
- More than 60 fps, our own way: the scene drawn again in between the game's frames, at 90, 120, 144, 240 or whatever the screen shows, on every platform; the game's speed, scores and netplay unchanged (done)
- Lossless Scaling frame generation (2x to 4x, 120 to 240 fps) with your own copy of Lossless Scaling (PC, Vulkan) (done)
- Stereoscopic 3D with depth by layer (stars behind, playfield on the screen, HUD in front): side by side for 3D TVs, full side by side for VR headsets and viewers, top and bottom, red/cyan, passive
- Native sound output (SDL3, float) with separate music and effects volume, and the game's surround mix as 5.1 or for headphones (done)
- Your own music in place of the game's: MP3, OGG, FLAC or WAV files in the `Music` folder, for the levels, the menus or single tracks
- Gamepad twin-stick, keyboard and mouse, Wii Remote pointer, touch controls on Android
- In-game menu (Start + Select or Guide on the controller, F10 or Android's Back; gamepad, keyboard, mouse or touch) with the launcher's settings: display, picture, 3D, sound, hacks and more, changed while the game runs where they can be; Play online to host or find a game, and online a Netplay page with the players, their ping, the input delay and the chat
- Netplay for up to 4 players: lockstep input exchange at the game's controller update, join by address or code, UPnP, the host's save shared, join codes and a public game browser (no IP addresses on screen), a version check so everyone runs the same build, chat and a player list in the lobby and in game (T / F2), kick and mute, leave and drop handling, hardened against forged packets and bad names, chat or saves ([tools/matchmaker/](tools/matchmaker/README.md) for codes; deploy with `tools/deploy-cloudflare.ps1`)
- Online leaderboards on a free Cloudflare Worker, shown in the launcher, opt-in, never with hacks on or after a save state ([leaderboard/](leaderboard/README.md); on our server since 2026-12-15)
- Lambda unlocked without a DS (done)
- True widescreen and ultrawide (more of the playfield, nothing stretched), and 4:3 (done)
- Skip the safety and logo screens with a button press, or automatically (done)
- Save states in the in-game menu (F5 / F8), screenshots (F9), three save files, vibration strength (done)
- Texture packs, with an option to save the game's textures for making one (done)
- Restart from the in-game menu; Android can share its log for bug reports (done)
- Add to Steam from the launcher, with our own artwork (done)
- Portable by default: settings and saves next to the program (done)
- Button and key remapping in the in-game menu, stick dead zone and swapped sticks (done)
- Pauses when a gamepad disconnects, and if you like when you switch to another window (or just mutes); an FPS counter in the picture (done)
- Save backups to go back to, and saves brought over from Dolphin or a Wii's SD card (done)
- Hacks page with Gecko codes to toggle (infinite lives, infinite bombs, weapon modifier, all galaxies open, plenty of Geoms, or your own) (done)
- Up to 4 players on one PC, each with a gamepad or one on the keyboard, set on the launcher's Controls page
- A launcher in the game's neon-on-black look, with big text for a TV across the room that grows with the window, laid out for 4:3, 16:9, ultrawide and phones; an About page with the version, an update check and links (done)
- Every setting on the command line too, see [COMMAND_LINE.md](COMMAND_LINE.md) (done)

## Game files
You need your own disc image of Geometry Wars: Galaxies (USA), RGLE7D
(ISO, RVZ or WBFS). Its `main.dol` has SHA-1
`a09042346f63a1569fe51b5a6da8b65e2c4f31db`.

## Installing a release
Unpack it, start `gwgrecomp` and pick your disc image. Its files are unpacked
once, then Play starts the game: its code is translated as you play, so there
is nothing to compile. Nothing else
needs installing: Windows' C++ runtime comes with it, and on Linux and the
Steam Deck it uses what a desktop system has (glibc 2.38 or newer: Ubuntu
24.04, Debian 13, Fedora 39 and later). The graphics card's own driver, with
Vulkan, is the one thing to keep up to date. (No release is
out yet.)

### Slow phone or PC
- Settings > Display > **Quality**: Light, or Lightest for a steady 30 fps at
  half the work (the game's speed stays the same). Phones start at Light.
- Settings > Picture > **Glow** at "Only the game's own" is the lightest.
- Android: Settings > Advanced > **GPU driver** takes another Vulkan driver,
  as the .zip it comes in. On Snapdragon phones Turnip is often faster. If a
  driver fails, the phone's own is back at the next start.
- If the picture is wrong or missing, try another **Graphics backend** in
  Advanced: OpenGL ES on a phone, Direct3D 11 on older Intel graphics.

## Building
See [BUILDING.md](BUILDING.md).

## Programs (Windows)
`build\moderngekko\gwgrecomp.exe` is the launcher and
`build\moderngekko\gwgrecomp-game.exe` the game, both with the game's icon.
Settings, saves, `log.txt` and crash reports go in the `user` folder beside
them (portable mode, the default), unless `--user-dir <path>` says otherwise.
On Linux and the Steam Deck the programs keep ModernGekko's names
(`moderngekko-run`, `ModernGekko`).

## Reporting a crash
Everything the game prints goes to `log.txt` in the user folder (the run
before it is kept as `log-previous.txt`). When it crashes it saves a report
to `crash_log.txt` there, and keeps the last ten in `crash-logs/` (on Windows
each with a `.dmp` minidump). Please attach `crash_log.txt`, `log.txt` and
the `.dmp` when reporting a problem. The report has the build's version, where
it crashed (with function names on Windows when `gwgrecomp-game.pdb` is
beside the exe), the game's own CPU state, and the last lines printed.
If a report from Windows shows only offsets (`gwgrecomp-game.exe+0x...`),
`tools\resolve-crash.ps1` names them from the build's .pdb (run it before
rebuilding).

## Credits
- [ModernGekko](https://github.com/ExpansionPak/ModernGekko) and
  [DolRecomp](https://github.com/ExpansionPak/DolRecomp), on
  [Dolphin](https://dolphin-emu.org) (GPL-2.0-or-later)
- [lsfg-vk](https://github.com/PancakeTAS/lsfg-vk) (MIT) and
  [DXVK](https://github.com/doitsujin/dxvk)'s shader compiler (zlib), in
  `lib/lsfg` (from our BattleTanx: Global Assault Recompiled), for Lossless
  Scaling frame generation; [SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) (MIT)
- Hacks: Gecko codes by Corey64

## License
GPL-3.0. See [COPYING](COPYING). `lib/lsfg` keeps its own licenses
(`LICENSE-lsfg-vk.md`, `LICENSE-dxvk.txt`). Songs are decoded with miniaudio
and stb_vorbis (public domain / MIT). Nothing from Lossless Scaling
is in this repository or a release.
