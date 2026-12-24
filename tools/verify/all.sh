#!/bin/bash
# all.sh RUN NAME... : builds each program of the names anew and tests it: its suite, the gates, and an end-to-end run.
#   cpu-x11 gl-wayland cpu-wayland    by its backend and its window, in build-verify-<name>
#   musl-x11 musl-wayland             the one static file, built in the shell of musl.nix
#   gl-x11                            the program of build, which verify.sh has built and tested: the gates and the run
# There are never more jobs than cores (cores.sh): the builds share one count of them.
# verify.sh --all calls it and says what each variable is:
#   LEAVE   the names of tests to leave out, for ctest -E; empty leaves none out
#   DRY     not empty: the commands are printed and not run
# The names wait in one row, and each display that is free takes the next: as many of them at once as there are 3
# physical cores for each, at most 3 (on one core the program has no workers, and search_too_large_contracts fails).
# A Wayland suite runs in a Weston: in one on the display, or, for the program that draws with the card, in one without a
# screen.
V=$(cd "$(dirname "$0")"; pwd); T=$(cd "$V/../.."; pwd); cd "$T" || exit 2
R=$1; shift; . "$V/cores.sh"; count=${#CPUS[@]}; all=$(cores 0 "$count")
export PYTHONDONTWRITEBYTECODE=1

where() { [ "$1" = gl-x11 ] && echo build || echo "build-verify-$1"; }
is_wayland() { [ "${1#*-}" = wayland ]; }
do_it() { if [ -n "$DRY" ]; then echo "+ $*"; else "$@"; fi; }

# ---- One build: a job of the make below, whose count of jobs it shares ----

configure() {
  local backend=${1%-*} musl=OFF; [ "$backend" = musl ] && { backend=cpu; musl=ON; }
  echo cmake -S . -B "$(where "$1")" -DCMAKE_BUILD_TYPE=Release -DANTHRACITE_BACKEND="$backend" -DANTHRACITE_WINDOW="${1#*-}" \
    -DANTHRACITE_MUSL="$musl" -DANTHRACITE_WESTON="$WESTON" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
}
in_its_shell() {
  if [ "${1%-*}" = musl ]; then
    do_it nix-shell --pure --keep TMPDIR --keep MAKEFLAGS --keep MAKELEVEL musl.nix --argstr window "${1#*-}" --run "$2"
  else
    do_it bash -c "$2"
  fi
}
build() {
  local b s=$SECONDS r; b=$(where "$1"); do_it rm -rf "$b"
  in_its_shell "$1" "env -u MAKEFLAGS $(configure "$1") && make -C $b check-build"; r=$?
  [ -n "$DRY" ] || echo "$r $((SECONDS - s))" > "$R/$1/build.end"; return $r
}
if [ "$1" = --build ]; then build "$2" > "$R/$2/build.log" 2>&1; exit; fi

# ---- The parts of a test ----

told() { grep -E 'tests passed|\*\*\*|Not Run|crashes_of' "$1"; }
suite() {
  local n=$1 d=$2 jobs=$3 b r inside=(); b=$(where "$n")
  is_wayland "$n" && inside=(python3 "$T/tests/win_wl/in_weston.py" --on "$([ "$n" = gl-wayland ] && echo card || echo "$d")" "$WESTON")
  local command=(env -C "$b" DISPLAY="$d" "${inside[@]}" ctest -LE perf ${LEAVE:+-E "$LEAVE"} --parallel "$jobs" --output-on-failure)
  if [ -n "$DRY" ]; then do_it "${command[@]}"; return; fi
  [ -z "$LEAVE" ] || echo "$n atlanan testler:" $(ctest --test-dir "$b" -N -R "$LEAVE" | sed -n 's/.*Test *#[0-9]*: //p')
  "${command[@]}" > "$R/$n/ctest.log" 2>&1; r=$?; told "$R/$n/ctest.log" | sed "s/^/$n /"; return $r
}
gates() {
  local n=$1 bad=0 gate
  for gate in c_bindings os_calls c_arith; do
    if [ -n "$DRY" ]; then do_it python3 "tools/lint/$gate.py" --build-dir "$(where "$n")"; continue; fi
    python3 "tools/lint/$gate.py" --build-dir "$(where "$n")" > "$R/$n/$gate.log" 2>&1 || { bad=1; echo "BASARISIZ: $n $gate"; }
    tail -1 "$R/$n/$gate.log" | sed "s/^/$n /"
  done
  return $bad
}
end_to_end() {
  local n=$1 d=$2 r inside=(); is_wayland "$n" && inside=("$WESTON")
  local command=(python3 tools/verify/end_to_end.py "$(where "$n")" "$R/$n/end_to_end" "$d" "${inside[@]}")
  if [ -n "$DRY" ]; then do_it "${command[@]}"; return; fi
  "${command[@]}" > "$R/$n/end_to_end.log" 2>&1; r=$?; tail -1 "$R/$n/end_to_end.log" | cut -c1-600 | sed "s/^/$n /"; return $r
}
# What a frame of the processor's drawing may take (perf_budget.py --drawing). Alone, after everything else.
budgets() {
  local n=$1 r command=(env -C "$(where "$1")" ctest -R '^performance_budgets$' --verbose)
  if [ -n "$DRY" ]; then do_it "${command[@]}"; return; fi
  "${command[@]}" > "$R/$n/budgets.log" 2>&1; r=$?; grep -E 'budget OVER|SKIP|tests passed' "$R/$n/budgets.log" | sed "s/^/$n /"; return $r
}
# timed NAME PART COMMAND... : what came of it is a line of the results
timed() {
  local n=$1 part=$2 s=$SECONDS r; shift 2; "$@"; r=$?
  [ -n "$DRY" ] || echo "sure $n $part $((SECONDS - s))"
  [ $r = 0 ] || { echo "BASARISIZ: $n $part"; echo "$n $part" >> "$R/failed"; }
}

# ---- What a display does ----

# The next name of the row, which is one shorter then.
next_name() { flock "$R/row.lock" sh -c 'head -n 1 "$1"; sed -i 1d "$1"' sh "$R/row"; }
one_name() {
  timed "$1" kapilar gates "$1"
  [ "$1" = gl-x11 ] || timed "$1" testler suite "$1" "$2" "$3"
  timed "$1" uctan_uca end_to_end "$1" "$2"
}
on_display() { local n; while n=$(next_name); [ -n "$n" ]; do one_name "$n" "$1" "$2" > "$R/$n.txt" 2>&1; done; }

# ---- Everything ----

anew=(); for n in "$@"; do do_it mkdir -p "$R/$n"; [ "$n" = gl-x11 ] || anew+=("$n"); done
s=$SECONDS
if [ -n "$DRY" ]; then for n in "${anew[@]}"; do build "$n"; done
elif [ ${#anew[@]} -gt 0 ]; then
  { echo ".PHONY: ${anew[*]}"; for n in "${anew[@]}"; do printf '%s:\n\t+@bash "%s" "%s" --build %s\n' "$n" "$V/all.sh" "$R" "$n"; done; } > "$R/builds.mk"
  taskset -c "$all" make -k -f "$R/builds.mk" --jobs="$count" "${anew[@]}" > "$R/builds.log" 2>&1
  echo "sure derlemeler $((SECONDS - s))"
fi
built=()
for n in "$@"; do
  if [ "$n" = gl-x11 ] || [ -n "$DRY" ]; then built+=("$n"); continue; fi
  r=1 took=0; [ -s "$R/$n/build.end" ] && read -r r took < "$R/$n/build.end"
  if [ "$r" = 0 ]; then echo "$n derleme tamam sure $took"; built+=("$n"); continue; fi
  echo "BASARISIZ: $n derleme"; echo "$n derleme" >> "$R/failed"
  grep -nE ' error[: ]|undefined|\*\*\* ' "$R/$n/build.log" | head -8 | cut -c1-300
done
lanes=$((PHYSICAL / 3)); [ "$lanes" -le 3 ] || lanes=3; [ "$lanes" -ge 1 ] || { lanes=1; echo "UYARI: $PHYSICAL fiziksel cekirdek az"; }
each=$((count / lanes))
if [ -n "$DRY" ]; then
  for i in $(seq 0 $((lanes - 1))); do echo "# ekran :$((5 + i)).0 cekirdek $(cores $((i * each)) $each)"; done
  for n in "${built[@]}"; do one_name "$n" ":5.0 (ya da bos olan)" "$each"; done
  for n in "${built[@]}"; do case "$n" in cpu-*|musl-*) timed "$n" butce budgets "$n" ;; esac; done
  exit
fi
printf '%s\n' "${built[@]}" > "$R/row"
for i in $(seq 0 $((lanes - 1))); do
  ( taskset -cp "$(cores $((i * each)) $each)" $BASHPID > /dev/null; export PYTHON_CPU_COUNT=$each; on_display ":$((5 + i)).0" "$each" ) &
done
wait; for n in "${built[@]}"; do cat "$R/$n.txt"; done
for n in "${built[@]}"; do case "$n" in cpu-*|musl-*) timed "$n" butce budgets "$n" ;; esac; done
[ ! -s "$R/failed" ]
