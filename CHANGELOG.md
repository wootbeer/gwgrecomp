# Changelog

## [Unreleased]

### Fixed
- Android: the sound could stay off after a phone call or another app
  ([#1](https://github.com/wootbeer/gwgrecomp/issues/1)).

## [0.1.0 Beta] - 2026-12-29

The first release, a beta that is well tested on Windows and Android. Changes are
listed against the original Wii game.

### Added
- Runs on Windows, Linux and Android. Steam Deck should work but is untested,
  let me know.
- Widescreen and ultrawide that show more of the playfield.
- Higher resolutions, anti-aliasing and texture filtering.
- Framerates above 60 fps, at the same game speed.
- Extra glow, CRT, scanlines, LCD, sharpening and color settings.
- Stereoscopic 3D.
- Lossless Scaling frame generation on PC, with your own copy of it.
- Online play for up to 4 players: join codes, public games, chat, and PC with
  Android.
- Online leaderboards.
- Keyboard and mouse, gamepads and touch controls, all remappable.
- In-game menu with every setting (Start + Select, F10, or Back on Android).
- Save states, screenshots, three save files, save backups, and saves imported
  from Dolphin or a Wii.
- Your own music and texture packs.
- Hacks: Gecko codes to toggle, or add your own.
- 5.1 or headphone surround sound, separate music and effects volume.
- Launcher with Add to Steam and an update check.
- Android: loads other GPU drivers, like Turnip, and shares its log from the app
  icon.
- Command line options for every setting.
- crash_log.txt generates upon crash.

### Changed
- The warning and logo screens can be skipped.
- Settings and saves are kept in the game's own folder.

### Fixed
- The Lambda galaxy opens without the DS game.
- The leaderboards work again, on a new server (Nintendo's closed).
