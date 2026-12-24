#!/bin/bash
# verify.sh : the full verification, in parallel lanes after one clean build (docs/skill.md §4).
#   lints, tests, golden (:5.0) | traces, images, math (:5.0) | screenshots a (:6.0) | screenshots s (:7.0)
# then the performance budgets alone. Everything stays on the cores of ANTHRACITE_VERIFY_CORES (cores.sh: 0-11 when it
# is not set, or a list as 6-11,18-23); the screenshot lanes have the last third of them to themselves, because a
# starved window is not drawn yet when its picture is taken. Exit 0 only when all is clean.
# Inputs, references and the comparison programs (not in git): .cache/verify (ANTHRACITE_VERIFY_DATA); logs and outputs: .cache/verify/run/<time>.
#
# verify.sh --all [option ...] : the same, and then every other program this tree can be on Linux (all.sh): cpu-x11
# gl-wayland cpu-wayland musl-x11 musl-wayland, each built anew, with its tests, the gates and an end-to-end run.
#   --only NAME,...      these alone; gl-x11 is the one that is verified without --all
#   --no-named-sockets   leaves out the tests that open a socket with a name, and tells which they are
#   --dry-run            prints what all.sh would do, and does nothing
# Weston is the one of the shell, or ANTHRACITE_WESTON.
V=$(cd "$(dirname "$0")"; pwd); T=$(cd "$V/../.."; pwd); cd "$T" || exit 2
. "$V/cores.sh"; N=${#CPUS[@]}; taskset -cp "$(cores 0 $N)" $$ > /dev/null || exit 2
if [ -z "$ANTHRACITE_VERIFY_SHELL" ]; then
  export ANTHRACITE_VERIFY_SHELL=1; exec nix-shell "$T/shell.nix" --run "bash '$V/verify.sh'$([ $# = 0 ] || printf ' %q' "$@")"
fi
ALL=; NAMES="gl-x11 cpu-x11 gl-wayland cpu-wayland musl-x11 musl-wayland"; LEAVE=; DRY=
wrong() { echo "YANLIS SECENEK: $*"; exit 2; }
if [ $# -gt 0 ]; then [ "$1" = --all ] || wrong "$1"; ALL=1; shift; fi
while [ $# -gt 0 ]; do
  case "$1" in
    --only) for n in ${2//,/ }; do [[ " $NAMES " = *" $n "* ]] || wrong "$n"; done; [ -n "$2" ] || wrong --only; NAMES=${2//,/ }; shift 2 ;;
    --no-named-sockets) LEAVE='^(wayland_window|cpu_buffers_contracts|card_window)$'; shift ;;
    --dry-run) DRY=1; shift ;;
    *) wrong "$1" ;;
  esac
done
# What all.sh needs beside the shell. Nothing is asked for when no name is a Wayland one.
all_ready() {
  WESTON=${ANTHRACITE_WESTON:-$(command -v weston)}
  if [ ! -x "$WESTON" ] && [[ "$NAMES" = *wayland* ]]; then echo "WESTON YOK: shell.nix'e pkgs.weston ya da ANTHRACITE_WESTON"; return 1; fi
  XDOTOOL=$(bash "$V/tool.sh" xdotool xdotool) && IMPORT=$(bash "$V/tool.sh" import imagemagick) || return 1
  XKB=${XKB:-$(nix-build '<nixpkgs>' --no-out-link -A xkeyboard_config 2>/dev/null | head -1)/share/X11/xkb}
  [ -d "$XKB/symbols" ] || { echo "XKB YOK: $XKB"; return 1; }
  export LEAVE DRY WESTON XDOTOOL IMPORT XKB
}
[ -z "$ALL" ] || all_ready || exit 2
[ -z "$DRY" ] || { bash "$V/all.sh" "$T/.cache/verify/run/dry" $NAMES; exit; }
D=${ANTHRACITE_VERIFY_DATA:-$T/.cache/verify}
own() { [[ " $NAMES " = *" gl-x11 "* ]]; }   # the program of build is verified here
own && { [ -d "$D/ref/layout" ] && [ -d "$D/in/corpus" ] && [ -d "$D/harness" ] || { echo "REFERANS YOK: $D"; exit 2; }; }
mkdir -p "$D"
exec 9> "$D/lock"; flock -n 9 || { echo "BASKA BIR DOGRULAMA KOSUYOR"; exit 2; }
rm -rf "$D/run"; R=$D/run/$(date +%Y%m%d-%H%M%S); mkdir -p "$R"; export R; t0=$SECONDS
bash "$V/xephyrs.sh" 9>&- || exit 1
if own; then
  rm -rf build
  cmake -S . -B build -DCMAKE_BUILD_TYPE=Release > "$R/build.log" 2>&1 &&
    cmake --build build --target check-build --parallel $N >> "$R/build.log" 2>&1 ||
    { echo "DERLEME KIRIK"; tail -20 "$R/build.log"; exit 1; }
  echo "sure derleme $((SECONDS-t0))"
fi
tests() {
  local a b c d e
  python3 tools/lint/ats_purity.py --all; a=$?; python3 tools/lint/ats_modules.py; b=$?
  python3 tools/lint/c_arith.py --build-dir build; c=$?; cd build
  [ -z "$LEAVE" ] || echo "gl-x11 atlanan testler:" $(ctest -N -R "$LEAVE" | sed -n 's/.*Test *#[0-9]*: //p')
  DISPLAY=:5.0 ctest -LE perf ${LEAVE:+-E "$LEAVE"} --parallel $(((N + 1) / 2)) --output-on-failure > "$R/ctest.log" 2>&1; d=$?; grep -E 'tests passed|\*\*\*' "$R/ctest.log"
  DISPLAY=:5.0 ctest -L golden --output-on-failure > "$R/golden.log" 2>&1; e=$?; grep -E 'tests passed|\*\*\*' "$R/golden.log"
  [ "$a$b$c$d$e" = 00000 ]
}
budgets() { local a; (cd build; DISPLAY=:5.0 ctest -R performance_budgets -V) > "$R/budgets.log" 2>&1; a=$?
  grep -oE 'budget ok first counter.(alloc_calls|heap_allocs).*' "$R/budgets.log"; return $a; }
bad=0; names=(); pids=()
lane() { n=$1; cores=$2; shift 2; ( a=$SECONDS; taskset -cp $cores $BASHPID > /dev/null; "$@"; s=$?; echo "sure $n $((SECONDS-a))"; exit $s ) > "$R/$n.txt" 2>&1 9>&- & names+=("$n"); pids+=($!); }
if own; then
  M=$((N < 3 ? N : N * 2 / 3)); most=$(cores 0 $M); screens=$(cores $((N < 3 ? 0 : M)) $N)   # 0-7 and 8-11 of 0-11
  lane testler $most tests; lane izler $most bash "$V/compare.sh" "$T" "$R"
  lane ekran_a $screens bash "$V/shots.sh" "$T" "$R" a 6; lane ekran_s $screens bash "$V/shots.sh" "$T" "$R" s 7
  for i in "${!pids[@]}"; do wait "${pids[$i]}"; s=$?; cat "$R/${names[$i]}.txt"; [ $s = 0 ] || { echo "BASARISIZ: ${names[$i]}"; bad=1; }; done
  budgets || { echo "BASARISIZ: butce"; bad=1; }
fi
[ -z "$ALL" ] || bash "$V/all.sh" "$R" $NAMES 9>&- || bad=1
echo "sure toplam $((SECONDS-t0))"; [ $bad = 0 ] && echo "SONUC TEMIZ" || echo "SONUC FARKLI: $R"
exit $bad
