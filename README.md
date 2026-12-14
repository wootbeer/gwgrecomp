# Geometry Wars: Galaxies (Wii) Recompiled and Port

A native PC port of Geometry Wars: Galaxies (Wii), made by statically
recompiling the game with [DolRecomp](https://github.com/ExpansionPak/DolRecomp)
and running it on [ModernGekko](https://github.com/ExpansionPak/ModernGekko),
a runtime built on [Dolphin](https://dolphin-emu.org/).

Unofficial, and not affiliated with the rights holders. **No game data is
included.** You need your own dump of the game to build or play this.

Status: early work. Plays on Linux (built from source); Windows builds in CI but is untested with the game. See [PLAN.md](PLAN.md).

## Planned features
- Windows, Linux and Steam Deck, Android later
- Bloom/glow and anti-aliasing matching the console, plus higher resolutions and widescreen
- Picture options: MSAA/SSAA, FXAA, anisotropic and forced texture filtering, upscaling filters, VSync, extra bloom, color correction and a CRT look (done)
- Lossless Scaling frame generation (2x to 4x, 120 to 240 fps) with your own copy of Lossless Scaling (PC)
- Gamepad twin-stick, keyboard and mouse, Wii Remote pointer, touch controls on Android
- Netplay co-op
- Lambda unlocked without a DS (done)
- True widescreen and ultrawide (more of the playfield, nothing stretched), and 4:3 (done)
- Skip the safety and logo screens with a button press, or automatically (done)
- Portable by default: settings and saves next to the program (done)
- Hacks page with Gecko codes to toggle (infinite lives, infinite bombs, weapon modifier, or your own) (done)
- Every setting on the command line too, see [COMMAND_LINE.md](COMMAND_LINE.md) (done)

## Game files
You need your own disc image of Geometry Wars: Galaxies (USA), RGLE7D
(ISO, RVZ or WBFS). Its `main.dol` has SHA-1
`a09042346f63a1569fe51b5a6da8b65e2c4f31db`.

## Building
See [BUILDING.md](BUILDING.md).

## License
GPL-3.0. See [COPYING](COPYING).
