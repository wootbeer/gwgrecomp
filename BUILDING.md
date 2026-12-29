# Building

You need your own disc image of Geometry Wars: Galaxies (USA), RGLE7D, as
ISO, RVZ, WBFS or any format Dolphin reads. Nothing from the game is in
this repository.

## Linux (Ubuntu/Debian)

```bash
sudo apt-get install -y git ninja-build build-essential pkg-config cmake \
  libevdev-dev libudev-dev libsystemd-dev libbluetooth-dev libasound2-dev \
  libpulse-dev libgl1-mesa-dev libegl-dev libxrandr-dev libxi-dev libx11-dev libxext-dev \
  libxcursor-dev libxss-dev libxtst-dev libdbus-1-dev libgtk-3-dev \
  wayland-protocols libwayland-dev libxkbcommon-dev libdecor-0-dev libvulkan-dev
```

```bash
git clone https://github.com/wootbeer/gwgrecomp
```

```bash
cd gwgrecomp && make submodules && make tools
```

```bash
make extract ROM="/path/to/Geometry Wars - Galaxies (USA).rvz"
```

```bash
make run
```

- `make tools` builds ModernGekko (the runtime), DolRecomp (the
  recompiler) and `dolphin-tool` (to read your disc). The first build
  takes a while: it is most of Dolphin.
- `make extract` copies the game partition into `game/RGLE7D` and checks
  `main.dol`'s SHA-1.
- `make run` starts the game. Settings and saves go in `user/`. Options go in
  `RUN_ARGS="--graphics OGL"`.

The game's code is translated to your processor's as it runs (Dolphin's JIT, with our
hooks). `config/CodeAddresses/RGLE7D.bin` lists where its pieces begin
(addresses, no code): they are translated a little each frame during the first
screens, so play doesn't wait for it.

### A module compiled ahead

`make recompile` (`tools\build-windows.ps1 recompile`) turns `main.dol` into a
native module in `modules/` with DolRecomp, as this port first worked.
`make run USE_MODULE=1`, or `run -UseModule` on Windows, plays with it. It gives the
same results (the two can play each other online), but uses about twice the
processor time, so nothing uses it by itself any more. Options:
`BACKEND=llvm` (needs LLVM 19/20), `TOOLCHAIN=gcc|clang`.

### The module's profile

`config/ModuleProfiles/RGLE7D.profdata` says which paths of the translated code
run most (function names and counts, nothing from the game itself). Clang lays
the code out for it, which takes about a fifth off the game's CPU use, and
building takes no longer. Every build uses it when the compiler is clang: on
Linux `make recompile` picks clang if it's installed, unless you pass
`TOOLCHAIN=gcc`. GCC and MSVC can't read it.

After a change to the recompiler that alters much of the generated code, record
it again with `tools/module-profile.sh` (`build`, `play` a few times, `save`).
Until then, functions that changed are built without it.

## Steam Deck

In Desktop Mode, open Konsole, then:

```bash
git clone https://github.com/wootbeer/gwgrecomp
```

```bash
cd gwgrecomp && tools/steamdeck.sh "/path/to/Geometry Wars - Galaxies (USA).rvz"
```

The script builds everything in an Ubuntu 24.04 distrobox (SteamOS itself is
not changed), extracts your disc, and adds two entries to
Steam: **Geometry Wars: Galaxies** (the game, fullscreen) and **Geometry
Wars: Galaxies Launcher** (settings, Hacks page, netplay; works with the
Deck's controls). Keep Steam open while it runs; it asks to add each one.
Back in Gaming Mode they are under Library, Non-Steam.

- The first build is long (it is most of Dolphin). To update later, run
  `git pull` and the script again, without the disc.
- The game runs on SteamOS directly. If this SteamOS is too old for the
  build, the launch script starts it through the distrobox instead.
- The Deck's controls work without setup: with no controller chosen, the
  game uses keyboard and mouse plus the first gamepad it finds, which is
  Steam Input's. Use Steam's default gamepad layout for it.
- The screen is 16:10, so there are thin bars above and below the game's
  16:9 picture; the HUD is laid out for 16:9.
- Options: `--no-steam` (skip adding to Steam), `--rebuild`, `--box <name>`.

## Android

Needs no desktop build: fetch the submodules, then build the APK from `android/`
in Android Studio or with Gradle: see [android/README.md](android/README.md).

## Windows

Install Visual Studio 2022 (or its Build Tools) with "Desktop development
with C++", plus Git, CMake and Ninja. Then, in a PowerShell window:

```powershell
git clone https://github.com/wootbeer/gwgrecomp
```

```powershell
cd gwgrecomp; tools\build-windows.ps1 submodules; tools\build-windows.ps1 tools
```

```powershell
tools\build-windows.ps1 extract -Rom "C:\path\to\Geometry Wars - Galaxies (USA).rvz"
```

```powershell
tools\build-windows.ps1 run
```

The steps are the same as the Makefile's; `-RunArgs "--graphics D3D12"`
picks another renderer. `run` rebuilds the programs first, so after a `git pull`
it is enough; for the launcher, `tools` and then `launch`. (`recompile`, for a module
compiled ahead, takes minutes with Visual Studio's "C++ Clang Compiler for
Windows" and an hour or more with MSVC: `-Toolchain clang|msvc`.)

## Controls

The first run writes `user/Config/WiimoteNew.ini` (a Wii Remote with a
Classic Controller per player, the game's twin-stick controls). If no
controller is chosen, player 1 gets the keyboard plus the first gamepad
connected at that run. Delete the file to get the defaults again.

| | Gamepad | Keyboard (player 1) |
|-|-|-|
| Move | Left stick | W A S D |
| Aim and fire | Right stick | Arrow keys |
| A / B | A / B | Return / Backspace |
| X / Y | X / Y | X / Y |
| Bomb (L) | Left trigger | Space |
| R | Right trigger | Left Shift |
| ZL / ZR | Shoulders | Q / E |
| + / - | Start / Back | Esc / Tab |
| D-pad | D-pad | I J K L |

To change any of them, open the in-game menu (Start + Select, Guide or F10): Settings,
Buttons. Choose an action and press the new button or key; one already in use
trades places. They are kept in `user/Config/Buttons.ini`, apart from the
profile above, so they stay when the gamepad or the profile changes. The
gamepad ones apply to every local player.

**Sticks.** Controls also has a dead zone (raise it a little if a worn stick
moves the ship by itself) and Swap sticks, to move with the right one and fire
with the left. If a player's gamepad disconnects, the game pauses at the in-game
menu; online it goes on, with a notice.

**More players on one PC.** The launcher's Controls page has a row per player
under "Players on this PC": pick a gamepad for each, up to four, for the
game's Multi Player modes. The keyboard is player 1's as well as their
gamepad, or give it to another player as their own. Changing the list writes a
new profile; the one before it is kept as `user/Config/WiimoteNew-previous.ini`.
In netplay each PC plays with its player 1's controller.

On Android, touch controls stand in for a gamepad: see
[android/README.md](android/README.md#controls).

### Mouse aim

For keyboard and mouse, add this to `user/config.ini`:

```ini
[Input]
scheme=mouse
```

Player 1 then becomes a Wii Remote + Nunchuk, the game's pointer
controls. The next run replaces the old profile on its own. To go back,
remove the line (or set `scheme=twinstick`).

| | Keyboard and mouse | Gamepad |
|-|-|-|
| Move | W A S D | Left stick |
| Aim | Mouse | |
| Fire (B) | Left click | Right trigger |
| Bomb (Nunchuk Z) | Right click / Space | Left trigger |
| A | Return | |
| + / - | Esc / Tab | |
| D-pad | Arrow keys | |

The game pauses when the controller type changes; choose Resume.

## Graphics

Settings go in `user/config.ini`. The renderer is Vulkan by default;
if the game crashes or shows nothing, try another:

```ini
backend=opengl
```

On Windows, `backend=d3d11` and `backend=d3d12` are also offered. Try
Direct3D 11 first on older Intel graphics, whose Vulkan drivers are often
the problem.

### Picture

Under `[Video]` in `config.ini`, or on the command line (see
[COMMAND_LINE.md](COMMAND_LINE.md)):

| Key | Values | |
|-|-|-|
| `resolution` | `auto` (default: matches the window; phones start at `1280x720`), `1920x1080`, `2560x1440`, `3840x2160`... | The internal render size (Dolphin's integer scales of the Wii's 640x528). `--scale 1`-`12` sets the multiple directly. |
| `antialiasing` | `off`, `msaa2`, `msaa4` (default), `msaa8`, `ssaa2`, `ssaa4`, `ssaa8` | Smooths the game's thin vector lines. SSAA also shades every sample: sharper, much heavier. |
| `auto_resolution` | `false` (default on PCs), `true` (default on Android) | Lowers the internal resolution a step at a time while the graphics chip can't keep up; a step that doesn't help is taken back. Vulkan only. |
| `fxaa` | `false` (default), `true` | Edge smoothing on the finished picture, for weak GPUs instead of MSAA. |
| `frame_rate` | `60` (default), `30`, any rate from 61 to 500, `screen` | Above 60: smoother motion, [below](#more-than-60-frames-a-second). `30` draws and shows every other frame: about half the work for the graphics chip, and steadier on a slow one than a rate that keeps dropping from 60. The game's speed is the same. |
| `shader_compile` | `ubershaders` (default), `background` (phones start with it), `wait` | What is drawn while a new effect's shader is being made: the effect, by one big shader that is slow on weak chips; nothing, for a moment; or the picture waits. Advanced > New effects. |
| `anisotropy` | `1`, `2`, `4`, `8`, `16` (default) | Anisotropic texture filtering. |
| `texture_filter` | `game` (default), `smooth`, `sharp` | Force smooth (linear) or sharp (nearest) texture filtering. |
| `upscale_filter` | `default`, `bilinear`, `bicubic`, `bspline`, `mitchell`, `sharp`, `area` | How the picture is scaled to the window. `area` is the sharpest downscale from a render larger than the window; `sharp` keeps pixels crisp at low resolutions. |
| `vsync` | `true` (default), `false` | Wait for the display; off can tear. |
| `bloom` | `game`, `low`, `medium` (default), `high` | `game` is only the game's own glow, exactly as it draws it. The others add light that spreads smoothly from bright lines, on top of it. |
| `glow_size` | `small`, `medium` (default), `large` | How far the added glow reaches. |
| `sharpen` | `0` to `100` (default `40`) | Crisper edges on lines and text. |
| `scanlines` | `false` (default), `true` | The dark gaps between an old TV's lines. |
| `brightness`, `contrast`, `gamma` | `0.5` to `2` (default `1`) | Color correction. |
| `saturation` | `0` to `2` (default `1`) | `0` is black and white. |
| `crt` | `false` (default), `true` | A CRT's darker midtones. |
| `curve` | `false` (default), `true` | An old TV's bent glass, darker at the corners. |
| `lcd` | `false` (default), `true` | The fine lines between a handheld screen's dots. |

**Quality** on the Display page sets the resolution, anti-aliasing, filtering
and frame rate at once: Lightest (30 fps), Light (where phones start),
Balanced or Full (where PCs start). On a slow graphics chip also try **Glow**
at "Only the game's own" and Advanced > New effects at "Leave them out until
ready".

In the launcher and the in-game menu, **Look** on the Picture page sets all of
these at once: Neon (the default), Neon with full glow, Arcade monitor, or The
Wii's picture (nothing added).

`fxaa`, the glow, sharpening and the color settings run as one post-processing
pass, which the program writes to `user/Shaders/moderngekko-picture.glsl` at
start; with The Wii's picture it doesn't run. The glow is made just before it
(`VideoCommon/Glow.cpp`): the picture in linear light, halved up to seven times
and blended back up.

```ini
[Video]
resolution=2560x1440
antialiasing=msaa8
bloom=low
```

### More than 60 frames a second

The game runs at 60 steps a second and draws one picture for each. With
`frame_rate=120` (Display > Frame rate, in the launcher or in the game) the port
draws pictures in between as well: it keeps the drawing commands of the
last two frames, finds each line, shape and spark of one in the other, and
has the graphics chip draw the scene again with everything part of the way.
They're real pictures at full resolution, not guesses from finished ones, so
nothing smears; what has no partner (it just appeared) shows up with its own
frame.

- Any rate works, also ones that aren't a multiple of 60 (90, 144, 165).
  `frame_rate=screen` takes the screen's. It is never more than the screen shows.
- The game itself is untouched: speed, controls, scores, saves and online games
  are the same, and the players of one game can each use their own rate.
- What you see is up to one game frame (a 60th of a second) later, as with any
  in-between pictures.
- Each picture is another drawing of the scene for the graphics chip. When the PC can't keep
  up, there are fewer of them for a while and the game keeps its speed.
- It works with every backend, on Android too (on a phone with a fast
  screen), and not together with Lossless Scaling's.

### Frame generation (Lossless Scaling)

Lossless Scaling's frame generation (LSFG 3.1) shows two to four pictures
per game frame: 120 to 240 fps from the game's 60, so it wants a screen
that fast. It needs your own copy of
[Lossless Scaling](https://store.steampowered.com/app/993090/Lossless_Scaling/):
its `Lossless.dll` is found in Steam's default library, in a
`lossless_scaling` folder in `user/` or beside the program, or wherever
`lossless_dll=` says. Nothing from Lossless Scaling is in this repository
or a release. Vulkan only (`backend=vulkan`); not on Android.

| Key | Values | |
|-|-|-|
| `framegen` | `off` (default), `2x`, `3x`, `4x` | Pictures per game frame. |
| `framegen_mode` | `quality` (default), `performance` | Performance is lighter on the GPU and rougher in fast motion. |
| `lossless_dll` | a path | Your `Lossless.dll`, if it isn't found by itself. |

The first start reads the shaders out of the DLL (a few seconds) and
caches them in `user/Cache/lsfg-shaders.bin`. It adds about one game frame
of delay. With VSync on, the display paces the pictures; off, they're
spread over the game's frame time. Lossless Scaling guesses the pictures
between from the finished frames, so fast motion can smear, as in the
Lossless Scaling app. Experimental.

### 3D (stereoscopic)

The game projects its 3D view itself and hands the GPU flat (orthographic)
draws, which Dolphin's stereoscopy leaves alone, so the port adds depth by
layer: hooks around the game's drawing passes tell Dolphin how far back each
pass is. The starfield sits behind the screen, the playfield (grid, ships,
geoms, particles) on it, and the score and lives display in front of it.
The galaxy map's real 3D view gets Dolphin's own stereo.

| `stereo=` | |
|-|-|
| `off` (default) | |
| `sbs` | Side by side, each eye half the width: 3D TVs and glasses. |
| `vr` | Side by side, each eye at full resolution: phone VR headsets and VR desktop viewers (e.g. Virtual Desktop, Bigscreen, Steam's SBS player). Use a window twice as wide as tall per eye, e.g. 3840x1080. |
| `tab` | Top and bottom. |
| `anaglyph` | Red/cyan glasses. |
| `passive` | Line interleaved, for passive 3D monitors. |
| `quadbuffer` | OpenGL quad-buffered stereo (`backend=opengl`, pro GPUs). |

`stereo_depth=` (0-100, default 20) is how far apart the eyes are: it
scales the layers' depth too. `stereo_convergence=` (0-200, default 100) is
how much of the galaxy map's 3D view comes out of the screen (the layers
don't use it), and `stereo_swap=true` swaps the eyes (cross-eyed viewing).
Red/cyan and passive combine the eyes in a shader of their own, so the
picture options' shader (FXAA, glow rings, colour, CRT) is off in those
two modes.

### Screen shape

The game draws for the Wii's 16:9 or 4:3 setting itself, with its menus and
HUD laid out for each. On top of its 16:9 mode the port adds true
widescreen: on a screen wider than 16:9 you see more of the playfield at
the sides, nothing is stretched, and the HUD and menu bars spread to the
edges. Set it with `aspect=` under `[Video]`:

| `aspect=` | |
|-|-|
| `auto` (default) | Fits the window: true widescreen at its shape when it's 16:9 or wider (21:9, 32:9...), following resizes; 16:9 with bars on a narrower window (16:10, e.g. Steam Deck). Identical to `16:9` on a 16:9 screen. |
| `21:9`, `32:9`, ... | That shape exactly, whatever the window (bars where the window differs). Any shape of 16:9 or wider. |
| `16:9` | The game's own 16:9, centred with bars on other shapes. |
| `4:3` | The game's 4:3 mode, for 4:3 screens such as the Retroid Pocket. |
| `stretch` | 16:9 stretched to fill the window (the picture is distorted). |

The picture is 640 game pixels wide stretched across the screen, so on an
ultrawide screen a higher internal resolution keeps it sharp.

### Sound

The game outputs stereo, or Dolby Pro Logic II surround when the Wii is set
to Surround. Set it with `sound=` under `[Audio]`:

| `sound=` | |
|-|-|
| `stereo` (default) | Stereo. |
| `headphones` | The game's surround mix, decoded and played as speakers around your head. For any headphones; needs the port's own sound output. |
| `surround` | The game's surround mix, decoded to 5.1 for 5.1 speakers or headsets. |
| `prologic` | Surround encoded in stereo, for an AV receiver that decodes Pro Logic II. |

```ini
[Video]
aspect=4:3
[Audio]
sound=surround
```

The sound plays through the port's own output (`audio_output=native`, the
default): the game's voices are still mixed by Dolphin's AX code, but the
music and the effects come out as separate parts, are mixed in float with
your volumes and play through SDL3, kept about 60 ms ahead of the speakers.
`audio_output=dolphin` uses Dolphin's mixer and backends instead (`--audio`
picks the backend); the port falls back to that by itself if no sound device
opens.

| Key | |
|-|-|
| `volume=` | 0-100, everything (default 100) |
| `music_volume=` | 0-100, the music (native output) |
| `effects_volume=` | 0-100, everything but the music (native output) |
| `own_music=` | `false` (default) or `true`: your own songs in place of the game's music (native output) |

The launcher has the three as sliders.

Compiled shaders are kept in `user/Cache/Shaders`, so the stutter while new
effects first show up only happens once. Delete that folder if a graphics
driver update makes things look wrong.

### Your own music

In the launcher, Sound, **Songs** adds files for the levels or the menus (on
Android this is the only way in: the folder is the app's own). By hand: the game
makes a `Music` folder in its user folder (see "Where settings and
saves go") with a `README.txt`. Put `.mp3`, `.ogg`, `.flac` or `.wav` files in:

- `Music/Levels`: play in the levels, in a random order.
- `Music/Menus`: play in the menus.
- `Music` itself: a song (or a folder of songs) named after one of the game's
  tracks plays for that one only: `Title`, `Galaxy`, `Mission Select`,
  `Theme`, `In Game 1`, `In Game 2`, `Evolved`, `Co-op`, `Rock Remix`,
  `Loop 1` to `Loop 8`. A number may follow (`Title 2.mp3`). A song with any
  other name counts as one for the levels.

Which planets play which track goes by the start of their names (from the game's
`Level/Galaxy.bin`; the co-op planets, ending in -ama, too):

| Track | Planets |
|-|-|
| `Loop 1` | MIN..., FLI..., Trainer Duo |
| `Loop 2` | ORB... |
| `Loop 3` | SUR..., VAR... |
| `Loop 4` | CLA..., ZOO..., Trainer Eis |
| `Loop 5` | ROC... |
| `Loop 6` | MAS..., VIR... |
| `Loop 7` | LOS..., POR... |
| `Loop 8` | BAT... |

`Evolved` is Retro Evolved, `Title` the title screen and main menus, `Mission
Select` the galaxy map and `Co-op` some of the multiplayer modes. `Theme`,
`Galaxy`, `In Game 1` and `In Game 2` are on the disc, but the game's program
doesn't name them.

They play at the volume the game gives its music, from the next time a track
starts; tracks without a song keep the game's. It is off at first: turn it on under
Settings, Sound: **Your own music**. It changes nothing for other players
online.

## Intro screens

The Wii Remote safety screens and the logos are skipped when you press any
button (`skip_intro=press`, the default). `skip_intro=auto` skips them
without a press; `skip_intro=off` shows them all as on the Wii. It goes in
`config.ini`, or use `--skip-intro` for one run.

The game's loading before them runs as fast as the PC can go, without sound.
The log's `start:` line says how long a start took.

## Where settings and saves go

Everything lives next to the program by default (portable mode): the first
run writes `portable.txt` beside the executable and keeps settings, saves,
controller profiles and the shader cache in the `user/` folder beside it.
Delete `portable.txt` to use the profile folder instead
(`~/.local/share/gwgrecomp` on Linux, `%LOCALAPPDATA%\gwgrecomp` on Windows). If the program's folder can't be written
to, the profile folder is used. `--portable` and `--user-dir <path>` choose
for one run. `make run` and `build-windows.ps1 run` use the repository's
`user/` folder.

Every setting can also be given on the command line for one run, without
changing `config.ini`; see [COMMAND_LINE.md](COMMAND_LINE.md).

## The launcher's settings

`make launch` (or `build-windows.ps1 launch`) opens the launcher: Play
(from a savestate if you pick one), and pages: **Display**, **Picture**,
**3D**, **Sound**, **Controls**, **Gameplay**, **Advanced**, **Hacks**,
**Online** (leaderboards), **Netplay** (host or join) and **Game disc**
(extract a disc image). A change is saved to `config.ini` right away and applies from the
next Play. The Android app has the same launcher and pages (it leaves out
what doesn't apply there, such as fullscreen and frame generation, and adds
the touch controls to Controls). Both draw them from one table of settings
in ModernGekko's `tools/settings_ui.cpp`, so a new setting goes there once.
Back (Escape, a gamepad's B, Android's Back) leaves a page.

In the game, Start + Select, the Guide button, F10 (Android: Back) or View > Menu and
Settings opens the same pages under **Settings**, for a gamepad, the
keyboard, the mouse or touch. Changes are saved and show at once; the ones
marked "Needs a restart" (3D mode, speakers, sound output, graphics backend,
frame generation, intro screens, save file, hacks, and going to or from the 4:3 mode)
wait for the next start. Typed settings (names, folders, hex values) are
only in the launcher. Online, what the host decides (screen shape, intro,
hacks) is left out.

## Save states, screenshots, save files and Steam

- **Save states:** in the in-game menu, Save state and Load state (a quick
  save and four slots). F5 makes the quick save and F8 goes back to it. The
  launcher can start from any of them. Loading takes medals, geoms and high
  scores back to that moment too. They are off online, and a new version of
  the program may refuse old ones: the game's own save is the one to rely on.
- **Screenshots:** F9 or the menu, into `user/ScreenShots` (the picture
  without menus or notices, at the resolution setting's size).
- **Save backups:** each time the game starts with new progress, its save is
  copied to `SaveBackups` in the user folder; the last 20 are kept. Gameplay >
  Save backups goes back to one, or uses a save from Dolphin (`gwgsave.dat`) or
  a Wii's SD card (`data.bin`).
  The save it replaces is kept there too.
- **Damaged files:** a line of `config.ini` that can't be read costs that
  setting only; the launcher says so and keeps the file as `config-damaged.ini`.
  A damaged save state isn't loaded, and the game goes on.
- **Save files:** Gameplay > Save file picks one of three saves, from the next
  Play. File 1 is `user/Wii` and `user/StateSaves`, file 2 `user/Wii-2` and
  `user/StateSaves-2`, and so on. A hosted online game uses the host's
  current file.
- **Restart the game:** in the in-game menu, for the settings that need it. It goes
  to the title by itself, past the screens you saw a moment ago.
- **Texture packs:** unpack one into `user/Textures`, in a folder of any name
  (Android: Display > Textures > Add a pack, a zip). Dolphin's format: PNG or
  DDS files named `tex1_...`. Tick Display > Texture pack to
  use them (off at first; also
  while playing). To make one, Advanced > Save the game's textures writes each
  texture the game shows to `user/Dump/Textures`; change the picture and keep
  the name.
- **Android logs:** long-press the app icon > Share log. After a crash the app
  offers it at the next start. IP addresses are left out.
- **Vibration:** Controls > Vibration, 0 (off) to 100.
- **Add to Steam** (launcher, Windows and Linux; shown when Steam is
  installed): adds the launcher as a non-Steam game with our own artwork
  (`icons/steam`, drawn by `tools/make-icon.py`). Steam has to close for it and
  is opened again. The old list is kept as `shortcuts.vdf.gwg-backup`.

Leaderboards take no scores from a run with hacks on or after loading a save
state. Bests made that way are noted in `user/leaderboard.ini`, so a later
clean run doesn't send them, and players who join an online game send nothing
(it is the host's save).

## Hacks

The launcher's **Hacks** page lists the Gecko codes in `user/Hacks/RGLE7D.txt` with a
checkbox each, and a menu for codes that take a value (the Weapon
Modifier's weapon). The choices are saved in `config.ini` as `hacks=` and
apply from the next Play:

```ini
[Hacks]
hacks=Infinite Lives, Weapon Modifier=2
```

The list starts with Corey64's codes from GameHacking.org: Infinite Lives,
Infinite Bombs and Weapon Modifier, and two of ours: All Galaxies Open and
Plenty of Geoms. What those two give stays in your save, so use another save
file (Gameplay page) to keep yours as it is. Codes that a newer version brings
are added to the end of your list. To add more, put them in
`user/Hacks/RGLE7D.txt` (the `.txt` download from GameHacking.org has the
right format: a title line such as `Name [author]`, the code lines, then
any notes; `0 = label` notes become the value menu). Codes run natively
every frame. RAM writes, conditionals and pointer codes work; codes that
run PowerPC code (C0/C2) can't work and are shown greyed out. Online,
hacks are off for everyone.

The launcher keeps its own settings in `build/moderngekko/user` (beside
the program). With no gamepad connected, Play starts with keyboard and
mouse.

## Online leaderboards

Off until you turn them on under **Settings > Online** (or
`leaderboard=true`). While on, the game's high score tables are read once a
second, and a new best of yours on any board is sent to the leaderboard
server, under the name you give there (empty: your netplay nickname).
Nothing is sent while hacks are on. Your install's key and the bests
already sent are kept in `user/leaderboard.ini`: keep that file to stay the
same player on the boards. If the server can't be reached, the port tries
again later (and on the next start).

The server is a small Cloudflare Worker in `leaderboard/`, which anyone can
deploy on Cloudflare's free plan; its README has the steps and the API.
The Online page shows the boards too: pick one for its best 25 and your own
place, or **Open them in a browser**. Your install's public number is only sent
along (to find your place) while the leaderboards are on.

## Packing a release for players

Players don't build anything. This packs the launcher and the game program:

```powershell
.\tools\build-windows.ps1 package
```

or `make package` on Linux. It writes `dist/gwgrecomp-v<version>-windows-x64.zip`
(or `-linux-x86_64.tar.gz`). The player unpacks it, starts `gwgrecomp` and
picks their own disc image; its files are unpacked once, then Play starts the
game, whose code is translated from them as it runs. Nothing of the game is in
the package: the packing stops at anything that looks like the disc's files or
a compiled module.

Everything the programs need goes along: on Windows Microsoft's C++ runtime, on
Linux libbluetooth. The packing stops if a program needs a library that is
neither packed nor part of every desktop system. A Linux package needs at least
the glibc of the system that built it: 2.38 when built on Ubuntu 24.04.

The standard Android app works the same way: see [android/README.md](android/README.md).

`VERSION` names the release; the launcher's update check expects the GitHub
release's tag to be `v<VERSION>`.

### Making a release

1. Once: `.\tools\make-keystore.ps1` makes the Android signing key and gives
   GitHub the secrets.
2. Set `VERSION` and add that version to `CHANGELOG.md`.
3. Run **Release** in the repository's Actions tab. It builds the Windows, Linux
   and Android downloads and puts them in a draft release with the changelog.
4. Look the draft over and publish it.

### Reading a Windows crash report

If it shows only offsets (`gwgrecomp-game.exe+0x...`), `tools\resolve-crash.ps1`
names them from the build's .pdb (run it before rebuilding).

## Lambda without a DS

Lambda opens when you sync with the DS game. The first start (the launcher's
or the game's) puts `user/GameSettings/RGLE7D.ini` in place, which
marks the sync as done, so Lambda is open on the galaxy map. To keep it
locked, delete the line under `[OnFrame_Enabled]` in that file before the
game saves (once saved, it stays unlocked in that save).

## Automated testing

`moderngekko-run --automation-dir <dir>` takes input, screenshot and
memory commands from files; `tools/automate.sh` writes them. For example,
with the game started that way:

```bash
tools/automate.sh <dir> press 6 classic_a=1
```

```bash
tools/automate.sh <dir> shot /tmp/shot.png
```
