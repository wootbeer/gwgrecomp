#!/bin/bash
# Records which paths of the game's translated code run most, for clang builds of
# the module (BUILDING.md, "The module's profile"). Linux, an extracted game and
# a display; apt install clang-19 libclang-rt-19-dev llvm-19 llvm-18. Build the
# module once first (make recompile).
#
#   tools/module-profile.sh build                      an instrumented module
#   tools/module-profile.sh play [runner options]      play; close the game normally
#   tools/module-profile.sh save                       writes config/ModuleProfiles
#
# "play" can be repeated; "save" adds the runs up.
set -euo pipefail
cd "$(dirname "$0")/.."
GAME=RGLE7D
OUT=build/module-profile
VER=${CLANG_VERSION:-19}
# Clang reads profiles of its own version and older: save in the oldest in use.
SAVE_VER=18
MODULE=$(head -1 modules/$GAME/active-module.txt)
case "${1:-}" in
build)
  mkdir -p $OUT
  # The active module's own configuration, with counters added.
  SRC=$(dirname "$MODULE")
  mapfile -t ARGS < <(grep -E '^(GAME_ID|GENERATED_DIR|GXRUNTIME_DIR|CHASSIS_ABI_DIR|MODULE_[A-Z_]+|RECOMPCORE_[A-Z_]+|DOLRECOMP_[A-Z_]+):' \
    "$SRC/module-build/CMakeCache.txt" | grep -Ev '^RECOMPCORE_MODULE_(PROFILE|ENABLE_IPO)' | sed 's/^/-D/')
  cmake -S lib/ModernGekko/vendor/dolphin/module-template -B $OUT/build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang-$VER "${ARGS[@]}" \
    -DRECOMPCORE_MODULE_PROFILE= -DRECOMPCORE_MODULE_ENABLE_IPO=OFF \
    -DCMAKE_C_FLAGS=-fprofile-instr-generate
  cmake --build $OUT/build
  ;;
play)
  shift
  LLVM_PROFILE_FILE="$PWD/$OUT/run-%p.profraw" build/moderngekko/moderngekko-run \
    --game game/$GAME --module $OUT/build/g${GAME}_recomp.so --user-dir $OUT/user "$@"
  ;;
save)
  mkdir -p config/ModuleProfiles
  llvm-profdata-$VER merge -sparse -text $OUT/run-*.profraw -o $OUT/all.proftext
  llvm-profdata-$SAVE_VER merge -sparse $OUT/all.proftext -o config/ModuleProfiles/$GAME.profdata
  ls -l config/ModuleProfiles/$GAME.profdata
  ;;
*)
  sed -n '2,12p' "$0"
  exit 2
  ;;
esac
