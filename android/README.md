# Android

An arm64 Android app (Android 11 or later, Vulkan). On first start it asks for your disc image and
extracts it into the app's own storage. There are two builds:

- **The standard app** (`GWGRecomp-v<version>-android.apk`): nothing of the game is in the
  APK. The game's code is translated on the device, from your own disc, piece by piece as the game
  gets to it; there is nothing to wait for or to compile first. The app knows from the start where
  the game's code pieces begin (`config/CodeAddresses/RGLE7D.bin`: addresses, no code) and
  translates them a little each frame during the first screens, so play doesn't stop for it;
  pieces it meets for the first time are added to the list in `user/CodeAddresses/`.
- **With your own recompiled game** (`...-android-own-game.apk`): the code from your desktop build
  is compiled into the APK, as on the desktop. That APK contains the game in translated form: keep
  it to yourself.

## Build

The standard app needs no desktop build: fetch the submodules (`make submodules
android-submodules`), then `cd android && ./gradlew assembleDebug`, or open `android/` in Android
Studio and press Run. (The NDK is 28.2.13676358, CMake 3.31.6; Android Studio offers to install them.)

With your own recompiled game:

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
4. Build with `-PownGame`:

   ```bash
   cd android && ./gradlew assembleDebug -PownGame
   ```

   The APK is `android/app/build/outputs/apk/debug/GWGRecomp-v0.1.0-android-own-game-debug.apk`.

With `-PownGame` the build stops with a message if `gwg.desktopDir` has no recompiled game. Any build
fails if one of the game's files (disc images, `main.dol`, the game's sound and texture files), or its
code in the standard app, would end up in the APK.

## Release signing

`./gradlew assembleRelease` signs the APK with the key in `android/keystore.properties`
(`tools\make-keystore.ps1` makes both; [the example](keystore.properties.example) shows what's in
it). GitHub's release build takes the same from the repository's secrets: `ANDROID_KEYSTORE` (the
key file as base64), `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS`. Without a key the APK is
unsigned.

## First start

Choose your Geometry Wars: Galaxies (USA) disc image (ISO, RVZ, WBFS...) in the system's file
picker. The app reads it in place (no copy of the image), extracts the game partition, checks
`main.dol` against the USA release and starts the game. Later starts go straight to the game.
Settings and saves are in the app's storage (`user/`, the same files as on the desktop:
`config.ini`, `Config/`, `GameSettings/`, `Hacks/`).

## Controls

Gamepads work through SDL (the same mapping as on desktop). Touch controls appear over the
game while no gamepad is used; with one connected (a handheld's own too), touch the screen to
show them, and they hide when the gamepad is used again:

- left stick: move, and choose in the game's menus; right stick: aim and fire. Each comes to
  the thumb: put it down anywhere on that side.
- **BOMB** (above the right stick), **OK** (beside it, menus' A)
- **MENU** (settings and quit), **BACK** and **START** (pause), small, along the top

In the game, press MENU, the phone's Back button, or Start + Select on a gamepad for the in-game menu: tap a row to choose it, or the
left or right side of a value to change it. It has the sound and picture settings, online the
players and the chat, Quit, and **Touch controls**: show them automatically (hidden while a
gamepad is used), always or never; size; opacity.

## Launcher and settings

Each start opens the launcher, the same as the desktop one: **Play** (from a savestate if you
pick one), **Quit**, and the settings pages (Display, Picture, 3D, Sound, Controls, Gameplay,
Advanced, Hacks, Online, Netplay), with touch, a gamepad or a keyboard. Back goes back a page, or quits on the first.
Settings are saved in `user/config.ini` as on the desktop; the touch controls' are there too
(`[Touch]`), shared with the in-game menu.

## Netplay

The launcher's **Netplay** page is the desktop's: nickname, join code or host address, UDP port
and input buffer, **Public game** (and a lobby name), then **Host**, **Join** or **Browse public
games**. The host's lobby shows a join code (its addresses stay under a closed fold); the other
player (on a phone or a PC) types the code, or picks the game from the public list, presses
**Ready**, and the host presses **Start**. Each device's player is its first gamepad, or the
touch controls without one; the touch controls drive that player's own Wii Remote. The host's
settings and save are used for the session (your own save isn't changed). **Leave** or Back
leaves the lobby.

In an online game, **Back** opens a menu: **Chat** (type a line and send), **Show or hide the players** (the
player list: who is playing, waiting or gone, ping, input delay) and **Touch controls**. Names
and chat are plain ASCII: accents and Cyrillic are spelled out, emoji are dropped.

A phone and a PC can be in one game, with either build: both need the same version and the same game
files. Recompiled game code and code translated on the device both give the same results on ARM as on a
PC. If two games ever differ, both say so. The
game runs in step, so a phone below full speed slows everyone down. In netplay every player skips the safety
and logo screens, the same way on every device.

## GPU drivers

On phones and handhelds with an Adreno GPU (Snapdragon), **Advanced > GPU driver** can load a
custom Vulkan driver, such as a Turnip build, in place of the phone's own; newer drivers often
run Dolphin better, especially on older Adreno chips. Download one (a `.zip` with `meta.json`,
as Turnip releases and AdrenoTools packages come, or a lone `.so`), press **Add a driver...**,
pick the file, then press Play. The driver is unpacked into `user/GpuDrivers/` and loaded
through libadrenotools, as in Dolphin's own app.

If the game shows no picture with it (the app closes, or the screen stays black and you close
it), the next start goes back to the phone's own driver and the launcher says so. **Remove**
deletes the chosen driver. It needs the Vulkan backend. Drivers made for Mali and Samsung's
Xclipse GPUs can be added the same way, but none has been tried here.

## Logs

Without a computer: hold the app's icon and choose **Share log** to send the latest run's log. It
also holds how Android saw the last runs end and Android's own log of the app, with the reason
for a crash and its call stack.

`adb logcat -s moderngekko` shows the game's log, with a line every 10 seconds of play: the
frame rate, the longest frame, how many took over 50 ms and the busiest threads, and in the build
without the game's code a "game code:" line: how much was translated, how much of it before it was
needed, and the most time it took in one frame. That is what to share if a phone runs the game slowly.

## Emulator

To run it in the emulator, build with `./gradlew assembleDebug -PgwgAbi=x86_64`. Without hardware
virtualization the emulator needs `ANDROID_I_WANT_MY_TCG=yes` and `-accel off`, and takes about
four minutes to the first screen.
