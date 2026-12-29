# Command line

`moderngekko-run` takes the options below. The settings options apply to
that run only: `config.ini` is not changed. `make run` passes extra options
through `RUN_ARGS="..."`, and `build-windows.ps1 run` through `-RunArgs`.

```bash
moderngekko-run --game game/RGLE7D --skip-intro auto --aspect 4:3 --fullscreen
```

## Settings

| Option | `config.ini` key | Values |
|-|-|-|
| `--resolution <W>x<H>` | `resolution` | the internal render size: `auto` (default: the window's) or e.g. `1920x1080` |
| `--fullscreen`, `--windowed` | `fullscreen` | `true`, `false` |
| `--graphics <backend>` | `backend` | `Vulkan`, `OGL`; on Windows also `D3D11`, `D3D12` |
| `--aspect <shape>` | `aspect` | `auto` (default: true widescreen at the window's shape), `21:9` or any shape of 16:9 or wider, `16:9`, `4:3`, `stretch` |
| `--scale <1-12>` | `resolution` | the internal resolution as a multiple of the Wii's 640x528 |
| `--antialiasing <mode>` | `antialiasing` | `off`, `msaa2`, `msaa4` (default), `msaa8`, `ssaa2`, `ssaa4`, `ssaa8` |
| `--texture-pack`, `--no-texture-pack` | `texture_pack` | texture packs in the `Textures` folder, default off |
| `--dump-textures`, `--no-dump-textures` | `dump_textures` | saves the game's textures to `Dump/Textures`, default off |
| `--fxaa`, `--no-fxaa` | `fxaa` | `true`, `false` |
| `--auto-resolution`, `--no-auto-resolution` | `auto_resolution` | lower the resolution while the GPU can't keep up (Vulkan); on for Android, off on PCs |
| `--frame-rate <n>` | `frame_rate` | `60` (default), `61`-`500` or `screen`: pictures drawn in between the game's (never more than the screen shows), `30`: every other frame is drawn; the game's speed is the same |
| `--shader-compile <mode>` | `shader_compile` | `ubershaders` (default), `background` (new effects are left out until their shader is ready), `wait` |
| `--anisotropy <n>` | `anisotropy` | `1`, `2`, `4`, `8`, `16` (default) |
| `--texture-filter <mode>` | `texture_filter` | `game` (default), `smooth`, `sharp` |
| `--upscale-filter <filter>` | `upscale_filter` | `default`, `bilinear`, `bicubic`, `bspline`, `mitchell`, `sharp`, `area` |
| `--vsync`, `--no-vsync` | `vsync` | `true` (default), `false` |
| `--bloom <level>` | `bloom` | `game` (only the game's own glow), `low`, `medium` (default), `high` |
| `--glow-size <size>` | `glow_size` | `small`, `medium` (default), `large` |
| `--sharpen <n>` | `sharpen` | `0` to `100`, default `40` |
| `--scanlines`, `--no-scanlines` | `scanlines` | `true`, `false` (default) |
| `--brightness`, `--contrast`, `--gamma <n>` | `brightness`, `contrast`, `gamma` | `0.5` to `2`, default `1` |
| `--saturation <n>` | `saturation` | `0` to `2`, default `1` |
| `--crt`, `--no-crt` | `crt` | `true`, `false` |
| `--curve`, `--no-curve` | `curve` | `true`, `false` (default) |
| `--lcd`, `--no-lcd` | `lcd` | `true`, `false` (default) |
| `--fps-overlay`, `--no-fps-overlay` | `fps_overlay` | `true`, `false` (default): frames per second in the picture's corner |
| `--background <what>` | `background` | while another window is in front: `play` (default), `mute`, `pause` |
| `--stick-dead-zone <n>` | `stick_dead_zone` | `0` (default) to `50` percent |
| `--swap-sticks`, `--no-swap-sticks` | `swap_sticks` | `true`, `false` (default): move with the right stick, fire with the left |
| `--framegen <n>` | `framegen` | `off` (default), `2x`, `3x`, `4x`: Lossless Scaling frame generation |
| `--framegen-mode <mode>` | `framegen_mode` | `quality` (default), `performance` |
| `--lossless-dll <file>` | `lossless_dll` | your copy of Lossless Scaling's `Lossless.dll` |
| `--stereo <mode>` | `stereo` | `off` (default), `sbs`, `vr`, `tab`, `anaglyph`, `passive`, `quadbuffer` |
| `--stereo-depth <n>` | `stereo_depth` | `0` to `100`, default `20` |
| `--stereo-convergence <n>` | `stereo_convergence` | `0` to `200`, default `100` |
| `--stereo-swap` | `stereo_swap` | `true`, `false` |
| `--sound <mode>` | `sound` | `stereo` (default), `headphones`, `surround`, `prologic` |
| `--audio-output <output>` | `audio_output` | `native` (default), `dolphin` |
| `--volume <n>` | `volume` | `0` to `100`, default `100` |
| `--own-music`, `--no-own-music` | `own_music` | your own songs from the `Music` folder in place of the game's; default off |
| `--music-volume <n>` | `music_volume` | `0` to `100`, default `100` |
| `--effects-volume <n>` | `effects_volume` | `0` to `100`, default `100` |
| `--vibration <n>` | `vibration` | the gamepad's, `0` (off) to `100`, default `100` |
| `--save-file <n>` | `save_file` | `1`, `2` or `3`: separate saves, default `1` |
| `--skip-intro <mode>` | `skip_intro` | `press` (default: any button skips the safety and logo screens), `auto` (skip without a press), `off` |
| `--scheme <scheme>` | `scheme` | `twinstick` (default), `mouse` |
| `--set touch=<mode>` | `touch` | Android's touch controls: `auto` (default: hidden while a gamepad is used; a touch shows them), `always`, `off` |
| `--set touch_size=<n>` | `touch_size` | `0` to `8` (default `2`) |
| `--set touch_opacity=<n>` | `touch_opacity` | `0` to `100` (default `30`) |
| `--leaderboard`, `--no-leaderboard` | `leaderboard` | `true`, `false` (default): send your best scores to the leaderboard server |
| `--leaderboard-url <url>` | `leaderboard_url` | the server (`https://...`); empty: the one the build carries, if any |
| `--leaderboard-name <name>` | `leaderboard_name` | the name on the boards (up to 16 characters shown); empty: the netplay nickname |
| `--show-fps`, `--hide-fps` | `show_fps_in_title` | `true`, `false` |
| `--hack <name>[=<value>]` (repeatable) | `hacks` | turn on a code from `user/Hacks/RGLE7D.txt` as well as those in `config.ini`, e.g. `--hack "Weapon Modifier=2"` |
| `--no-hacks` | | none of the codes in `config.ini` |
| `--set <key>=<value>` | any key | any `config.ini` setting, e.g. `--set sound=surround` |

An unknown key or a bad value stops the program with an error message, so a
typo doesn't go unnoticed.

## Netplay

| Option | `config.ini` key | |
|-|-|-|
| `--netplay-host` | | host a game |
| `--netplay-join <address or code>` | `address` | join a game, by the host's address or join code |
| `--netplay-browse` | | pick a public game to join |
| `--netplay-public <lobby name>` | `listed=1`, `lobby_name` | host: list the game in the public games, under this name (24 characters at most) |
| `--netplay-private` | `listed=0` | host: not listed (join code or address only) |
| `--netplay-port <port>` | `port` | default 2626 |
| `--nickname <name>` | `nickname` | |
| `--buffer <auto or 1-20>` | `buffer` | frames of input delay |
| `--controller <device>` (once per local player) | `controller1`..`controller4` | the controllers this computer plays with |

## Files and folders

| Option | |
|-|-|
| `--game <folder>` | the extracted game (with `sys/main.dol`); without it, the folder in `<user>/default-game.txt` |
| `--module <file>` | play with a module compiled ahead (`make recompile` builds one into `modules/`); without it, or with `none`, the game's code is translated as it runs |
| `--portable` | keep settings and saves in `user/` beside the program (the default; see below) |
| `--user-dir <folder>` | keep settings and saves in this folder |
| `--load-state <file>` | start from a save state |
| `--mods <folder>`, `--no-mods` | load mods from a folder, or none |

### Portable mode

By default everything is kept next to the program. On the first run the
program writes `portable.txt` beside itself and uses the `user/` folder
there. If `portable.txt` is deleted, the program uses the profile folder
instead: `~/.local/share/gwgrecomp` on Linux, `%LOCALAPPDATA%\gwgrecomp` on
Windows. An existing profile folder with a `config.ini` is kept in use. If
the program's folder can't be written to, the profile folder is used.

## Other options

| Option | |
|-|-|
| `--audio <backend>` | Dolphin's audio backend with `audio_output=dolphin`, e.g. `Cubeb`, `Pulse`, `ALSA` |
| `--title <text>` | window title |
| `--wayland`, `-X11` | Linux window system (X11 by default) |
| `--headless` | no window and no sound (for automated tests) |
| `--cache-affinity`, `--no-cache-affinity` | pin the emulation thread to cores sharing a cache |
| `--allow-interpreter` | with `--module`: translate as it runs if that module is for another version |
