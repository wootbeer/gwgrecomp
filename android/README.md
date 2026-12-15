# Android

An arm64 Android app (Android 11 or later, Vulkan). You build the APK yourself from your own
disc, the same way as the desktop build: the game's code is recompiled on your computer and
compiled into the APK. The APK contains none of the disc's files; on first start it asks for
your disc image and extracts it into the app's own storage.

## Build

1. Do the desktop build first, up to `make recompile` (or `tools\build-windows.ps1
   recompile` on Windows), with your disc: see [BUILDING.md](../BUILDING.md). That makes
   `modules/RGLE7D/` from your `main.dol`.
2. Fetch the extra Dolphin submodule Android needs (GPU driver loading):

   ```bash
   make android-submodules
   ```

   (On Windows: `git -C lib/ModernGekko/vendor/dolphin submodule update --init --recursive --depth 1 Externals/libadrenotools`.)

3. Copy `android/local.properties.example` to `android/local.properties` and set
   `gwg.desktopDir` to your checkout (forward slashes, also on Windows).
4. Open `android/` in Android Studio (it installs the NDK 28.2.13676358 and CMake 3.31.6 it
   asks for), pick your device and press Run. Or from the command line:

   ```bash
   cd android && ./gradlew assembleDebug
   ```

   The APK is `android/app/build/outputs/apk/debug/GWGRecomp-v0.1.0-android-debug.apk`.

The build stops with a message if `gwg.desktopDir` is not set or has no recompiled game, and
fails if any of the game's files (disc images, `main.dol`, the game's sound and texture files)
would end up in the APK.

## First start

Choose your Geometry Wars: Galaxies (USA) disc image (ISO, RVZ, WBFS...) in the system's file
picker. The app reads it in place (no copy of the image), extracts the game partition, checks
`main.dol` against the USA release and starts the game. Later starts go straight to the game.
Settings and saves are in the app's storage (`user/`, the same files as on the desktop:
`config.ini`, `Config/`, `GameSettings/`, `Hacks/`).

## Controls

Gamepads work through SDL (the same mapping as on desktop). Touch controls appear over the
game while no gamepad is connected:

- left stick: move; right stick: aim and fire
- **BOMB** (above the right stick), **OK** (above the left stick, menus' A)
- **BACK** and **PAUSE**, small, in the top corners

In the game, press the phone's Back button for the touch settings: show them automatically
(hidden while a gamepad is connected), always or never; size; opacity.

## Launcher and settings

Each start opens the launcher, the same as the desktop one: **Play** (from a savestate if you
pick one), **Quit**, and the settings pages (Display, Picture, 3D, Sound, Controls, Gameplay,
Hacks, Online), with touch, a gamepad or a keyboard. Back goes back a page, or quits on the first.
Settings are saved in `user/config.ini` as on the desktop; the touch controls' are there too
(`[Touch]`), shared with the in-game Back dialog.

## Logs

`adb logcat -s moderngekko` shows the game's log, with a line every 10 seconds of play: the
frame rate, the longest frame, how many took over 50 ms and the busiest threads. That is what
to share if a phone runs the game slowly.

## Status

See [PLAN.md](PLAN.md): builds; not yet run on a device.
