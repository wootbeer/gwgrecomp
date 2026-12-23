#!/usr/bin/env bash
# Drive a running moderngekko-run started with --automation-dir <dir>.
#   tools/automate.sh <dir> press <frames> key=value...   e.g. press 10 classic_a=1 classic_lx=1.0
#     (wii_*, nunchuk_*, classic_*: a, b, x, y, zl, zr, l, r, plus, minus, home,
#      dpad_up..., lx, ly, rx, ry from -1 to 1)
#   tools/automate.sh <dir> shot <file.png>
#   tools/automate.sh <dir> read <address> <size> <file>   (16 MiB at most)
#   tools/automate.sh <dir> write <address> <hex bytes>
#   tools/automate.sh <dir> save <file> | load <file>   (save states)
#   tools/automate.sh <dir> menu_back | menu_tap <x> <y>   (from 0 to 1; start the game with
#     GWG_TEST_MENU=touch or desktop: the in-game menu under automation)
#   tools/automate.sh <dir> stop
#   tools/automate.sh <dir> status
set -euo pipefail
dir=$1; shift
cmd=$1; shift
mkdir -p "$dir/commands"
seq_file="$dir/.seq"
n=$(( $(cat "$seq_file" 2>/dev/null || echo 0) + 1 )); echo $n > "$seq_file"
out="$dir/commands/$(printf '%06d' $n).txt"
tmp="$dir/.pending"
case "$cmd" in
  press)
    frames=$1; shift
    { echo "command=pad_frames"; echo "port=0"; echo "frames=$frames"; for kv in "$@"; do echo "$kv"; done; } > "$tmp" ;;
  shot)
    printf 'command=screenshot\npath=%s\n' "$(realpath -m "$1")" > "$tmp" ;;
  read)
    printf 'command=read_memory\naddress=%s\nsize=%s\npath=%s\n' "$1" "$2" "$(realpath -m "$3")" > "$tmp" ;;
  write)
    printf 'command=write_memory\naddress=%s\ndata=%s\n' "$1" "$2" > "$tmp" ;;
  save)
    printf 'command=save_state\npath=%s\n' "$(realpath -m "$1")" > "$tmp" ;;
  load)
    printf 'command=load_state\npath=%s\n' "$(realpath -m "$1")" > "$tmp" ;;
  menu_back)
    printf 'command=menu_back\n' > "$tmp" ;;
  menu_tap)
    printf 'command=menu_tap\nx=%s\ny=%s\n' "$1" "$2" > "$tmp" ;;
  stop)
    printf 'command=stop\n' > "$tmp" ;;
  status)
    cat "$dir/status.txt"; exit 0 ;;
  *) echo "unknown command $cmd" >&2; exit 1 ;;
esac
mv "$tmp" "$out"
