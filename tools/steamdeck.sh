#!/usr/bin/env bash
# Steam Deck (and other SteamOS / immutable Linux) setup.
#
# Run it in Desktop Mode, from the gwgrecomp folder, with your own disc:
#
#   tools/steamdeck.sh "/path/to/Geometry Wars - Galaxies (USA).rvz"
#
# It builds everything inside an Ubuntu 24.04 distrobox (SteamOS's own
# system stays untouched), extracts and recompiles your game, then adds
# "Geometry Wars: Galaxies" (the game, fullscreen) and "Geometry Wars:
# Galaxies Launcher" (settings, Hacks page, netplay) to Steam. Run it again
# to update after a git pull; the ROM is only needed the first time.
#
# Options: --box <name> (default gwgrecomp-build), --no-steam (skip adding
# to Steam), --rebuild (redo tools and the module).
set -euo pipefail

BOX=gwgrecomp-build
IMAGE=docker.io/library/ubuntu:24.04
ADD_TO_STEAM=1
REBUILD=0
ROM=
while [ $# -gt 0 ]; do
  case "$1" in
    --box) BOX=$2; shift 2 ;;
    --no-steam) ADD_TO_STEAM=0; shift ;;
    --rebuild) REBUILD=1; shift ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) ROM=$1; shift ;;
  esac
done

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GAME_ID=RGLE7D
BUILD=$ROOT/build/moderngekko
USER_DIR=$BUILD/user
APPS=${XDG_DATA_HOME:-$HOME/.local/share}/applications

say() { printf '\n== %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }

command -v distrobox >/dev/null ||
  die "distrobox not found (SteamOS 3.5 and later include it)"
if [ -n "$ROM" ]; then
  [ -f "$ROM" ] || die "not found: $ROM"
  ROM=$(realpath "$ROM")
elif [ ! -f "$ROOT/game/$GAME_ID/sys/main.dol" ]; then
  die "pass your disc image (ISO, RVZ, WBFS...): $0 /path/to/disc"
fi

# Run a command in the build box, in this folder.
inbox() { distrobox enter "$BOX" -- bash -c "cd \"\$1\" && shift && \"\$@\"" _ "$ROOT" "$@"; }

if ! distrobox list 2>/dev/null | awk -F'|' '{gsub(/ /,"",$2); print $2}' | grep -qx "$BOX"; then
  say "Creating the $BOX distrobox ($IMAGE)"
  distrobox create --yes --name "$BOX" --image "$IMAGE"
fi

say "Installing build packages in $BOX"
inbox sudo apt-get update -q
inbox sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -q \
  git python3 ninja-build build-essential pkg-config cmake \
  libevdev-dev libudev-dev libsystemd-dev libbluetooth-dev libasound2-dev \
  libpulse-dev libgl1-mesa-dev libegl-dev libxrandr-dev libxi-dev libx11-dev libxext-dev \
  libxcursor-dev libxss-dev libxtst-dev libdbus-1-dev libgtk-3-dev \
  wayland-protocols libwayland-dev libxkbcommon-dev libdecor-0-dev libvulkan-dev

say "Building the tools (the first build takes a while: it is most of Dolphin)"
[ -f "$ROOT/lib/ModernGekko/vendor/dolphin/CMakeLists.txt" ] || inbox make submodules
[ "$REBUILD" = 1 ] && inbox make clean-modules
inbox make tools JOBS="$(nproc)"

if [ -n "$ROM" ]; then
  say "Extracting your disc"
  inbox make extract ROM="$ROM"
fi

say "Recompiling the game"
inbox make recompile
inbox make user-settings USER_DIR="$USER_DIR"
[ -f "$USER_DIR/default-game.txt" ] || echo "$ROOT/game/$GAME_ID" > "$USER_DIR/default-game.txt"

say "Writing the launch scripts"
mkdir -p "$ROOT/build/steamdeck"
for kind in game launcher; do
  script=$ROOT/build/steamdeck/gwgrecomp-$kind.sh
  cat > "$script" <<EOF
#!/usr/bin/env bash
# Written by tools/steamdeck.sh. Starts the $kind; runs on SteamOS itself,
# or in the $BOX distrobox if this SteamOS is too old for the build.
ROOT="$ROOT"
BUILD="\$ROOT/build/moderngekko"
MODULE=\$(head -1 "\$ROOT/modules/$GAME_ID/active-module.txt" 2>/dev/null)
case "\$MODULE" in ""|/*) ;; *) MODULE="\$ROOT/\$MODULE" ;; esac
[ -f "\$MODULE" ] || MODULE=\$(ls -t "\$ROOT"/modules/$GAME_ID/*/g${GAME_ID}_recomp.so 2>/dev/null | head -1)
[ -n "\$MODULE" ] || { echo "no recompiled module; run tools/steamdeck.sh" >&2; exit 1; }
export STATICRECOMP_MODULE="\$MODULE"
WRAP=()
if ldd "\$BUILD/moderngekko-run" 2>&1 | grep -q "not found"; then
  WRAP=(distrobox enter "$BOX" --)
fi
EOF
  if [ "$kind" = game ]; then
    cat >> "$script" <<'EOF'
exec "${WRAP[@]}" "$BUILD/moderngekko-run" --game "$ROOT/game/RGLE7D" \
  --module "$MODULE" --user-dir "$BUILD/user" --fullscreen "$@"
EOF
  else
    cat >> "$script" <<'EOF'
export GWG_LAUNCHER_SCRIPT="$ROOT/build/steamdeck/gwgrecomp-launcher.sh"
cd "$BUILD" && exec "${WRAP[@]}" "$BUILD/ModernGekko" "$@"
EOF
  fi
  chmod +x "$script"
done

if ldd "$BUILD/moderngekko-run" 2>&1 | grep -q "not found"; then
  echo "note: this SteamOS lacks libraries the build needs, so the game will"
  echo "      start through the $BOX distrobox (slower to start, same speed)."
  ldd "$BUILD/moderngekko-run" 2>&1 | grep "not found" | sed 's/^/      /'
fi

say "Adding menu entries"
mkdir -p "$APPS"
desktop() { # file name exec
  cat > "$APPS/$1" <<EOF
[Desktop Entry]
Type=Application
Name=$2
Exec="$3"
Icon=$ROOT/icons/app.png
Categories=Game;
Terminal=false
EOF
}
desktop gwgrecomp.desktop "Geometry Wars: Galaxies" "$ROOT/build/steamdeck/gwgrecomp-game.sh"
desktop gwgrecomp-launcher.desktop "Geometry Wars: Galaxies Launcher" "$ROOT/build/steamdeck/gwgrecomp-launcher.sh"

if [ "$ADD_TO_STEAM" = 1 ]; then
  if command -v steamos-add-to-steam >/dev/null; then
    say "Adding to Steam (Steam must be running; check its window)"
    steamos-add-to-steam "$APPS/gwgrecomp.desktop" || true
    sleep 2
    steamos-add-to-steam "$APPS/gwgrecomp-launcher.desktop" || true
  else
    echo "steamos-add-to-steam not found: add $APPS/gwgrecomp.desktop to Steam"
    echo "with Games > Add a Non-Steam Game."
  fi
fi

say "Done"
echo "Game:     $ROOT/build/steamdeck/gwgrecomp-game.sh"
echo "Launcher: $ROOT/build/steamdeck/gwgrecomp-launcher.sh"
echo "In Gaming Mode both are under Library > Non-Steam."
