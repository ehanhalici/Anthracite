#!/bin/bash
# verify.sh : the full verification, in parallel lanes after one clean build (docs/skill.md §4).
#   lints, tests, golden (:5.0) | traces, images, math (:5.0) | screenshots a (:6.0) | screenshots s (:7.0)
# then the performance budgets alone. Everything stays on cores 0-11; the screenshot lanes
# have 8-11 to themselves, because a starved window is not drawn yet when its picture is taken. Exit 0 only when all is clean.
# Inputs, references and the comparison programs (not in git): .cache/verify (ANTHRACITE_VERIFY_DATA); logs and outputs: .cache/verify/run/<time>.
V=$(cd "$(dirname "$0")"; pwd); T=$(cd "$V/../.."; pwd); cd "$T" || exit 2
if [ -z "$ANTHRACITE_VERIFY_SHELL" ]; then
  export ANTHRACITE_VERIFY_SHELL=1; exec nix-shell "$T/shell.nix" --run "bash '$V/verify.sh'"
fi
D=${ANTHRACITE_VERIFY_DATA:-$T/.cache/verify}
[ -d "$D/ref/layout" ] && [ -d "$D/in/corpus" ] && [ -d "$D/harness" ] || { echo "REFERANS YOK: $D"; exit 2; }
exec 9> "$D/lock"; flock -n 9 || { echo "BASKA BIR DOGRULAMA KOSUYOR"; exit 2; }
taskset -cp 0-11 $$ > /dev/null || exit 2
rm -rf "$D/run"; R=$D/run/$(date +%Y%m%d-%H%M%S); mkdir -p "$R"; export R; t0=$SECONDS
bash "$V/xephyrs.sh" 9>&- || exit 1
rm -rf build
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release > "$R/build.log" 2>&1 &&
  cmake --build build --target check-build --parallel 12 >> "$R/build.log" 2>&1 ||
  { echo "DERLEME KIRIK"; tail -20 "$R/build.log"; exit 1; }
echo "sure derleme $((SECONDS-t0))"
tests() {
  local a b c d e
  python3 tools/lint/ats_purity.py --all; a=$?; python3 tools/lint/ats_modules.py; b=$?
  python3 tools/lint/c_arith.py --build-dir build; c=$?; cd build
  DISPLAY=:5.0 ctest -LE perf --parallel 6 --output-on-failure > "$R/ctest.log" 2>&1; d=$?; grep -E 'tests passed|\*\*\*' "$R/ctest.log"
  DISPLAY=:5.0 ctest -L golden --output-on-failure > "$R/golden.log" 2>&1; e=$?; grep -E 'tests passed|\*\*\*' "$R/golden.log"
  [ "$a$b$c$d$e" = 00000 ]
}
budgets() { local a; (cd build; DISPLAY=:5.0 ctest -R performance_budgets -V) > "$R/budgets.log" 2>&1; a=$?
  grep -oE 'budget ok first counter.(alloc_calls|heap_allocs|shape_heap_allocs).*' "$R/budgets.log"; return $a; }
bad=0; names=(); pids=()
lane() { n=$1; cores=$2; shift 2; ( a=$SECONDS; taskset -cp $cores $BASHPID > /dev/null; "$@"; s=$?; echo "sure $n $((SECONDS-a))"; exit $s ) > "$R/$n.txt" 2>&1 9>&- & names+=("$n"); pids+=($!); }
lane testler 0-7 tests; lane izler 0-7 bash "$V/compare.sh" "$T" "$R"
lane ekran_a 8-11 bash "$V/shots.sh" "$T" "$R" a 6; lane ekran_s 8-11 bash "$V/shots.sh" "$T" "$R" s 7
for i in "${!pids[@]}"; do wait "${pids[$i]}"; s=$?; cat "$R/${names[$i]}.txt"; [ $s = 0 ] || { echo "BASARISIZ: ${names[$i]}"; bad=1; }; done
budgets || { echo "BASARISIZ: butce"; bad=1; }
echo "sure toplam $((SECONDS-t0))"; [ $bad = 0 ] && echo "SONUC TEMIZ" || echo "SONUC FARKLI: $R"
exit $bad
