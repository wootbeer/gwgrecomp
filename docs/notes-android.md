# Working notes: Android

Status (2026-12-15): steps 1-4 build an APK (`assembleDebug`: libmain.so, the
game module, Sys, our defaults, touch controls, the launcher); not yet run on a
device.
Build steps are in [README.md](README.md).

Update (2026-12-27): the standard app has none of the game's code (`-PownGame`
compiles in your own recompiled game, for yourself). Tried on a Retroid Pocket 6:
about three minutes at 60 FPS and full speed, at most 16.5 ms of translating in
one frame while starting, 3.5 ms after that. The game's code is translated on the device by Dolphin's JIT. Translating all of it
up front with a compiler was ruled out: this game makes about 138 MB of C, and
gsrandroid's first start took minutes and could hang. See notes.md, "The app
without the game's code".

## Decisions

- **Same app shell as the owner's other Android ports** (ortarecomp, warecomp,
  snprecomp, btgarecomp): `android/` here, opened in Android Studio, Run
  installs a debug APK. ortarecomp is the closest model: it is on SDL3, as we
  are (Dolphin's `Externals/SDL`), so SDL's own Android pieces do the work:
  `SDLActivity` hosts the game, SDL's file dialog is the document picker,
  SDL reads `content://` files, SDL's gamepads.
- **Touch controls from descore** (the owner's, as in snprecomp and
  ortarecomp): `TouchControlsView` over SDL's surface, fed into player 1.
  Auto hides them while a gamepad is connected.
- **Your own disc, no game data in the repo.** The game code is recompiled
  from your `main.dol` on your computer and cross-compiled for arm64 into the
  APK you build, as the desktop builds compile it on your computer. The app
  asks for your disc image on first start, checks `main.dol`'s SHA-1 and
  extracts it into app storage. A packaging check fails the build if disc
  files (`*.iso`, `*.rvz`, `*.wbfs`, `*.dol`, `game/`) end up in the APK.
  Release APKs that contain the compiled game code need the owner's say first
  (btgarecomp's choice was to ship it; ask before doing the same here).
- arm64-v8a only. Match ortarecomp: compileSdk/targetSdk 35, minSdk 30,
  NDK 28.2.13676358, AGP and Gradle wrapper as there (Gradle 9.5.0).
- Renderer: Vulkan (Dolphin's backend already has the Android surface path,
  `WindowSystemType::Android` with an `ANativeWindow`). OpenGL ES as fallback
  later if a device needs it.

## Found so far (by reading the code)

- **The game code is portable.** DolRecomp's C output
  (`modules/RGLE7D/*/dolrecomp-output/generated`) and ModernGekko's runtime
  use no x86 intrinsics. The module is built by a small CMake project
  (`module-build/`), so the NDK's toolchain file is enough to build it for
  arm64. It is loaded with Dolphin's `Common::DynamicLibrary` (dlopen), which
  works from the APK's native library folder.
- **Window**: ModernGekko opens its window through Dolphin's NoGUI
  `Platform` (X11, Win32, macOS, headless); there is no Android one. Add a
  `PlatformAndroid` that takes the `ANativeWindow` from SDL's window
  (`SDL_PROP_WINDOW_ANDROID_WINDOW_POINTER`) and handles surface loss on
  pause/resume.
- **Dolphin's Android core calls Java** through `Source/Android/jni`
  (`IDCache`, `AndroidCommon`) for `content://` files (Common/FileUtil,
  IOFile, FileSearch), its input, OpenSL audio and more. Those expect
  Dolphin's own Java app. We keep files as plain paths in app storage, so a
  small stand-in for `AndroidCommon`/`IDCache` (no content URIs, which SDL
  handles before the core sees a path) avoids bringing in Dolphin's Java
  side. Input comes from SDL, sound from our native output (SDL3).
- ModernGekko's CMake skipped `InputOverrider.cpp` on Android; it is now
  always built (touch input goes through it).
- Host tools are not cross-compiled: `moderngekko-port` (DolRecomp) and
  `dolphin-tool` run on the desktop. Gradle takes the generated module
  sources from the desktop checkout (`make recompile` first) and stops with
  a clear message if they are missing.

## Done in step 1

- `android/` Gradle project (AGP 9.3.2, Gradle 9.5.0, NDK 28.2.13676358, CMake
  3.31.6, as ortarecomp), `android/CMakeLists.txt` the native side:
  - `libmain.so` is ModernGekko's runner (`tools/moderngekko_run.cpp`, the
    same as the desktop's `moderngekko-run`) built as a shared library;
    SDL_main.h makes its `main` SDL's entry point. Its stdout/stderr go to
    logcat (tag `moderngekko`).
  - `libgRGLE7D_recomp.so` is the game module, from the desktop checkout's
    `modules/RGLE7D/<hash>/dolrecomp-output/generated` (`gwg.desktopDir`).
- ModernGekko on Android (MG patch): `DOLPHIN_ANDROID_HOSTED` (Dolphin patch:
  no `Source/Android/jni`, no Dolphin Android input backend), SDL on, EGL on,
  `androidcommon` from Dolphin's AndroidCommon.cpp plus an IDCache stand-in
  generated from IDCache.h (`cmake/AndroidIDCacheStandIn.cmake`: lookups
  return null, the JNI env is SDL's). `src/runtime/platform_android.cpp`: the
  SDL window's ANativeWindow for Vulkan; pauses on background and gives the
  presenter the new surface on return; watches SDL events (SDL_AddEventWatch)
  since Dolphin's SDL input thread pumps them.
- Runner options: `--extract-disc <image> <folder>` (all platforms; Dolphin's
  DiscIO, the same result as `dolphin-tool extract`: checked byte for byte on
  Linux) and, on Android, `--sys-dir` (Dolphin's Sys, copied from the APK).
- Dolphin fix for libc++ (NDK): `PCAPDSPCaptureLogger`'s destructor defined
  where `Common::PCAP` is complete.
- App: `SetupActivity` (first start: document picker, extraction through the
  picked file's descriptor with progress, `main.dol` SHA-1 check, Sys and our
  default GameSettings/Hacks copied from the APK, again after each update),
  `GameActivity` (SDLActivity; libmain.so only; the runner's arguments). APK
  check: no disc images, `.dol`/`.rel` or the game's sound and texture files,
  nothing that starts like a Wii disc.

## Done in step 3 (touch controls)

- descore's touch module (`android/jni/descore/touch`, from ortarecomp,
  unchanged; built without its GL drawing) holds the layout and hit tests;
  `TouchControlsView` (Java, from ortarecomp) draws it over SDL's surface and
  passes touches in.
- `android/jni/gwg_touch.cpp` feeds the Classic Controller of player 1
  through Dolphin's `ciface::Touch` InputOverrider (the same hook Dolphin's
  own Android touch overlay uses): left stick moves, right stick aims and
  fires, BOMB is L, PAUSE is +, OK is A, BACK is B. An override only holds
  while touched, so a gamepad or keyboard still works alongside.
- Layout: sticks in the bottom corners, OK and BOMB above them, small BACK
  and PAUSE in the top corners clear of the game's score line (checked by
  rendering the layout over a 21:9 and a 16:9 gameplay frame).
- Back opens the touch settings (auto/always/off, size, opacity), kept in
  the app's preferences.

## Done in step 4 (settings)

- The settings pages are one table (ModernGekko `tools/settings_ui.cpp`: each
  setting's `config.ini` key, label, choices, one line of help and the
  platforms it's on) drawn with Dear ImGui by both launchers: the desktop
  one and Android's (`tools/launcher_android.cpp`). Same pages, same order,
  same words; a setting that doesn't apply on a platform is left out there
  (Android: no fullscreen, FPS in the title, backend choice or frame
  generation, so no Advanced page; desktop: no touch controls).
- Android's launcher runs in libmain before the game (`--launcher`, given by
  `GameActivity`): an SDL window with SDL's Vulkan renderer, made again
  after the app returns from the background, then closed before Dolphin
  opens the game's. Back is trapped for it (a page back, or quit); touch
  drags scroll a page.
- The touch settings moved from Android preferences to `config.ini`
  (`[Touch]`: `touch`, `touch_size`, `touch_opacity`); the in-game Back dialog
  and the launcher's Controls page edit the same values.
- Checked here: the desktop launcher (each page, saving, Back), and
  Android's launcher built for Linux at a phone's scale (2400x1080, 2.75x):
  layout, pages, Play handing over to the runner.

## Gaps found against the sibling ports (2026-12-26, not yet run on a device)

- **Window lost on the way to the background** (ortarecomp ef8fcf0): the renderer
  tried to make a swap chain without a window, then drew with none, and never came
  back. It now draws nothing until the next window (dolphin/0050); the window is
  also taken when Android swaps it without a pause. Reproduced on Linux with a
  stand-in Vulkan library: before, no picture ever again; after, back 15 of 15 times.
- **Fast cores**: without performance hints, all the game's threads were kept on
  the one fastest core of chips that have just one (Snapdragon 8, Exynos, Tensor).
  Now the next kind of core too, so there are at least two.
- **Frame rates above 60**: the window always asked for a 60 Hz screen; it now asks
  for the rate in the settings.
- **Custom drivers on Mali and Xclipse** were offered, but Dolphin loaded them on
  Adreno only and said nothing.
- Not needed here: ortarecomp's Mali pipeline fixes (its interpreter shaders never
  finished compiling; phones here build each scene's own shaders in the background).

## First reports from a phone (Retroid Pocket 6, 2026-12-26)

60 fps throughout at 1280x720 in the campaign and Retro Evolved. From its log and the owner:

- **A thread kept a whole core busy** ("Thread-4", 98%, always): SDL's
  `SDL_WaitEvent` on Android puts its end-of-poll marker in the queue on each
  pass, and that wakes the wait. Dolphin's gamepad thread now waits without the
  marker (dolphin/0052). It was also one of the threads kept on the fast cores,
  so on a slower phone it took one of them from the game.
- **Both touch sticks at once**: a touch control was let go whenever the
  gamepad's own input changed; a handheld's sticks report tiny changes at rest.
  Touch controls are now locked while a finger is on them, and the edges are
  taken out of Android's Back gesture, which cancels every finger.

From its second log and the owner (touch only):

- **The ship stopped now and then**: the game ignores a stick up to about 0.3 of
  the way (measured: 0.25 nothing, 0.35 moves), a third of the touch circle, and
  the thumb crosses it on each change of direction. Past a small rest area the
  touch stick is now beyond that at once. A thumb put down outside the circle did
  nothing: the stick now comes to it, and follows one that drifts away
  (`descore_touch_set_stick_zone`).
- **The game's menus** listen to the D-pad only, never the stick. The D-pad does
  nothing in play, so the touch move stick presses it too.
- **MENU** (the in-game menu) and **START** (was PAUSE) buttons; OK is by the
  right thumb, and the names are brighter.
- **Auto** with a handheld's own gamepad: a touch shows the controls, the gamepad
  hides them again.
- The touch code's messages reach the shared log (Dolphin takes SDL's over), and
  say when Android takes the fingers away. Drawing is once per frame, by the GPU.

After its third log ("playable now"): the touch controls' settings are a page of the
in-game menu, like the others, instead of an Android dialog. The controls show
around it and change at once.

Another round against warecomp, snprecomp and ortarecomp, patch by patch:

- **Shaders kept when the app is killed** (warecomp plume 0014): the driver's
  shader cache was only written when the game closed properly. Now a few seconds
  after new shaders too, and the list of effects seen as soon as one is added.
- **ARM GPUs**: Dolphin looked for vendor 0x13B6 (ARM is 0x13B5) or "Mali" in
  the name, so the larger ones since 2022 ("Immortalis") got none of its Mali
  workarounds.
- **Lower it when slow** (new, `auto_resolution`, on for Android): lowers the
  internal resolution a step at a time while the GPU can't keep up
  (`src/runtime/auto_resolution.cpp`).
- **Which gamepad**: a device with arrow keys only (a keyboard, a fingerprint
  reader's swipes) counted as the first gamepad and got the controls. One with
  two sticks goes first now. And the controller profile, written at the first
  start, now follows the gamepad that is connected: before, one first connected
  later was ignored (on PCs too).
- Performance hints start after 2 seconds of play, not 10.
- Already here or not needed: negative clip rectangles, failed shaders not tried
  again, present wait (not used), descriptor indexing (not used), depth and swap
  chain formats, game mode config, custom drivers.

None of the Mali or Xclipse parts has run on such a device.

## Step 5 so far (performance, not yet measured on a device)

- Frame pacing hints from warecomp (`src/game/perf.cpp`, measured there on
  an Adreno 619 Motorola): ModernGekko `src/runtime/android_perf.cpp`, run
  once a game frame from the runtime's frame hook. It tells Android, through
  the Performance Hint API (Android 13+), which threads the 60 fps frames
  depend on (those over 2% of a core: the game's CPU thread, Dolphin's GPU
  and audio threads) and how long each frame took, so they get faster cores
  or clocks when frames run late. Where a phone takes no hint sessions,
  those threads are kept on its fastest cores (highest top clock).
- Every 10 seconds of play, logcat (tag `moderngekko`) has the frame rate,
  the longest frame, how many took over 50 ms, and the busiest threads: the
  numbers to look at on a slow phone.
- The game's surface asks for 60 Hz (`ANativeWindow_setFrameRate`, fixed
  source), so a 90 or 120 Hz screen can run at 60 or a multiple instead of
  juddering.

## Steps

1. **Builds and boots**: the Android CMake path (`libmain.so` with SDL,
   ModernGekko and Dolphin's core; the module `libgRGLE7D_recomp.so`),
   `PlatformAndroid`, the `AndroidCommon` stand-in, app storage paths,
   logcat logging. Settings from `config.ini` as on desktop. Try on the
   owner's Retroid Pocket 6 with its built-in controller.
2. **First-start setup**: disc image picker, extraction with Dolphin's
   DiscIO (the code behind `dolphin-tool extract`), SHA-1 check, our default
   GameSettings and Hacks list.
3. **Touch controls** (descore): left stick moves, right stick aims and
   fires (the game's twin-stick Classic Controller), bomb, pause/menu, A/B
   for menus. Size and opacity options.
4. **Settings on Android**: a small settings screen in place of the desktop
   launcher (graphics, sound, controls, Hacks page).
5. **Performance and GPUs**: frame pacing, bloom on Adreno and Mali, the
   lessons from snprecomp/warecomp (Mali, Samsung) and ortarecomp (custom
   Turnip driver picker: done 2026-12-15, Advanced > GPU driver on Adreno,
   through Dolphin's own libadrenotools loader, with ortarecomp's installer
   and its "didn't start last time" fallback; not yet tried on a device). Lossless Scaling stays off on Android (ortarecomp
   measured it too slow on Adreno).
6. Netplay and leaderboards later. Leaderboards: done (2026-12-15).
   Netplay (2026-12-15): btgarecomp's session layer (notes.md, "Netplay"),
   dual core; the touch controls drive this phone's own port; not yet
   tried on phones.

## First run on a device (2026-12-26, Retroid Pocket 6)

The launcher and the import seemed to work; Play closed the app at once. Found by running an
x86_64 build in the Android 13 emulator:

- **Crash on Play**: Dolphin looks for Java classes of its own app (GameCube adapter, real Wii
  Remotes, network addresses, OpenSL). Ours doesn't have them, and Android ends an app that goes on
  after a failed lookup. They are skipped now.
- **Black screen after it**: the disc's file names are Shift-JIS, which Android's iconv doesn't
  know, so every name came out empty: on import and when the game opened a file. Dolphin's bundled
  libiconv was meant to be used, but the option was set in the wrong case (`USE_SYSTEM_Iconv`).
- The import checks every file's name and size now, and an import by the earlier version is noticed
  and asked for again.
- **A picked disc refused** ("not a disc image"), depending on where it is stored: the file was opened
  again by path, which needs the storage permission. The picked file's descriptor is used now. A WBFS
  image's search for its next part is skipped for it.
- log.txt and the crash reports were empty on Android: both have the game's output now, and arm64
  crashes their callers.

## Coming back from another app, or a file picker (2026-12-27, Retroid Pocket 6)

"Add a driver..." ended in a black screen, before any driver was loaded. Android takes the window
away as soon as another app is in front, a file picker too. SDL tells only event watches about it,
never the event queue, so the launcher's and the lobby's code for it had never run; SDL's own Vulkan
renderer then rebuilt itself and crashed. Now (ModernGekko `tools/menu_renderer.hpp`) the renderer
goes in an event watch and is made again afterwards, and both screens draw with OpenGL ES, which has
nothing to do with the game's Vulkan or a driver the player added. Tried in the emulator: the old app
crashes the first time, the new one came back each time, added a picked song and started the game.

- After a crash the app stayed open, black: ART kept the signal. The system ends it now.
- Left: in the background SDL waits, and the netplay lobby with it. Leaving the app to send a join
  code to a friend works only as long as the others' patience does.

## 120 pictures a second, and a driver of one's own (2026-12-28, Retroid Pocket 6)

- At 120 the game ran at 97 to 99% all the time, with 8 to 16 frames of 50 to 100 ms every 10 s, on
  a chip that was 70% idle: the video thread waited for the screen 58% of the time, and with many
  particles the rate fell back to 60. The PC's way (dolphin/0057: never wait, a picture without
  room is left out) was off here, for fear of drivers that can't answer at once. Android's own
  libvulkan does it, since Android 11, the oldest this runs on: it is on now.
- The added driver was found but not loaded: its hooks' folder was taken from the game module's
  path, and the app without the game's code has no module. It is libmain.so's folder now.
- SDL_Log says nothing once the game runs (Dolphin's controller code takes SDL's log).
- On the device: 100% speed and 120 with Turnip (Mesa 26) and with the phone's own driver, no frame
  over 27 ms in play. For the first minute only 110: the screen was judged while it still changed
  from 60 to 120. It isn't in the first 10 s now.
- The gamepad did nothing in the launcher: ImGui listens to the first one only, and on a phone
  anything with arrow keys counts as one (keys, a fingerprint reader). All of them now, in the PC's
  launcher and the netplay lobby too. Tried in the emulator with a made-up pad: arrows, A, B.
- At 3x with 2x MSAA the first 16 seconds dipped to 75% (Drone Select, most likely), with the rate
  back at 60: Android took a finished picture only after a long wait, 42% of the time in all. That
  wait is another thread's, but the next picture waited for that thread, and the game with it.
  Now that picture is tried again or left out (dolphin/0062), and so is the game's own when none
  are drawn in between; after 50 ms with nothing new it does wait. On the PC with 80 ms put in for
  every 30th picture: slowest second 67% before, 73% after, and the first 10 s 73% and 91%.
  The log says how long the longest took.
- The game's start asked the screen for 60 and then 120: it asks for 120 at once now.
- On the device that helped (slowest second 87%, was 75%) but frames of 50 to 113 ms were left. The
  same places without MSAA: a steady 120, nothing over 22 ms after the first 2 s, no sound missing.
  So with 2x MSAA at 3x the graphics chip can't draw Drone Select 120 times a second, and it drew
  them all the same: 300 of them in 10 s only to be left out, each putting it further behind. The
  rate was only halved when the game itself ran at under 95%. Now (dolphin/0063) a frame gets no
  pictures in between when the game had to wait for the chip, or one came too late because the one
  before was still being handed over; and with 10 such frames in a second it is 60 for a while.
  The log says when. On the PC, with a present too slow for 120: 53 left out in the first 10 s, not
  799, and 60 on the screen, not 22.
- On the device, 2x MSAA at 3x, three minutes: 100% all the time, no sound missing, one frame over
  50 ms (72, in the first 2 s). 60 three times, at the start and near the end, 120 in between.
