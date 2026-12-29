# Geometry Wars: Galaxies (2007 Wii) Recompiled and Port

You will need a disc image of your own copy of the game in order to play it.

A native Windows, Linux and Android port of Geometry Wars: Galaxies for the
Wii, on [ModernGekko](https://github.com/ExpansionPak/ModernGekko) and
[Dolphin](https://dolphin-emu.org)'s graphics and sound. The game's code is
translated from your own disc as you play, so there is nothing to compile.
A sister project of
[BattleTanx: Global Assault Recompiled](https://github.com/wootbeer/btgarecomp).

Unofficial, and not affiliated with the rights holders. **No game data is
included.** You need your own dump of the game to build or play this.

**Beta:** well tested on Windows and Android, and online play between the two. If you still find a bug, open an issue and attach
`log.txt`, and `crash_log.txt` if the game made one.

## Features
- Runs on Windows, Linux, Steam Deck (untested, let me know) and Android.
- True widescreen and ultrawide, showing more of the playfield. 4:3 too.
- High resolutions, anti-aliasing, and framerates above 60 fps at the same game
  speed.
- Glow, CRT, scanlines, LCD, sharpening and color settings, all optional.
- Online play for up to 4 players, with join codes, public games and chat. PC
  and Android can play together.
- Online leaderboards (off until you turn them on). Scores made with hacks or a
  save state don't count.
- Lambda is open without the DS game.
- Twin-stick controllers, keyboard and mouse, all remappable, and touch controls
  on Android. Up to 4 players on one PC.
- In-game menu with every setting: Start + Select, F10, or Back on Android.
- Save states, screenshots, three save files, save backups, and saves imported
  from Dolphin or a Wii.
- Your own music, texture packs, and Gecko codes (infinite lives and bombs, all
  galaxies open and more).
- 5.1 or headphone surround sound, separate music and effects volume.
- Skip the warning and logo screens.
- Stereoscopic 3D for 3D TVs, VR viewers and red/cyan glasses.
- Lossless Scaling frame generation on PC, with your own copy of it.
- Add to Steam from the launcher, with artwork.
- Portable: settings and saves stay in the game's folder.

## Game Files
You need Geometry Wars: Galaxies (USA), RGLE7D, as ISO, RVZ or WBFS. Its
`main.dol` has SHA-1 `a09042346f63a1569fe51b5a6da8b65e2c4f31db`.

Pick the file on the first start. It only has to be done once.

## Download
Get the latest build from the [Releases](https://github.com/wootbeer/gwgrecomp/releases) page.
- **Windows:** unzip it anywhere and run `gwgrecomp.exe`. Needs 64-bit Windows
  10 or 11. The C++ runtime is included.
- **Linux:** extract the `.tar.gz` and run `gwgrecomp`. Needs a distribution
  from 2024 or newer (glibc 2.38: Ubuntu 24.04, Debian 13, Fedora 39).
- **Android:** install the `.apk` (allow installs from your browser or file
  manager when asked). Needs Android 11 or newer, a 64-bit ARM device and
  Vulkan. Updates work with Obtainium.

Keep your graphics driver up to date, the game uses Vulkan.

## Steam Deck
In Desktop Mode:
1. Extract the Linux build somewhere that stays put, like `~/Games`.
2. Run `gwgrecomp` and pick your disc image.
3. Pick **Add to Steam** on the launcher.

Then play it from Gaming Mode.

## Slow phone or PC?
- Settings > Display > **Quality**: Light, or Lightest for a steady 30 fps.
- Settings > Picture > **Glow**: "Only the game's own".
- Android, Snapdragon: Settings > Advanced > **GPU driver** can load a Turnip
  driver from its `.zip`.
- Wrong or missing picture? Try another **Graphics backend** in Advanced.

## Reporting a bug
Attach `log.txt` and `crash_log.txt` from the `user` folder next to the game.
On Android, long-press the app icon and pick **Share log**.

## Building
See [BUILDING.md](BUILDING.md), and [android/README.md](android/README.md) for
Android. Command line options are in [COMMAND_LINE.md](COMMAND_LINE.md).

## Credits
- [ModernGekko](https://github.com/ExpansionPak/ModernGekko) and
  [DolRecomp](https://github.com/ExpansionPak/DolRecomp) by ExpansionPak
- [Dolphin](https://dolphin-emu.org)
- [lsfg-vk](https://github.com/PancakeTAS/lsfg-vk) and
  [DXVK](https://github.com/doitsujin/dxvk)'s shader compiler, for Lossless
  Scaling frame generation
- [libadrenotools](https://github.com/bylaws/libadrenotools), for Android GPU
  drivers
- Gecko codes by Corey64

## License
GPL-3.0, see [COPYING](COPYING). `lib/lsfg` keeps its own licenses.
