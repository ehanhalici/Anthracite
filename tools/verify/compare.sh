#!/bin/bash
# compare.sh TREE RUN : traces, decoded images and math pixels of the built TREE against the stored
# references. Run inside nix-shell; DISPLAY is always :5.0. Outputs go to RUN/<set>/.
V=$(cd "$(dirname "$0")"; pwd); T=$(realpath "$1"); R=$2; . "$V/cores.sh"
D=${ANTHRACITE_VERIFY_DATA:-$V/../../.cache/verify}; D=$(realpath "$D"); I=$D/in; H=$D/harness
B=$R/bin; mkdir -p "$B" "$R"/{in/edits,conf,small,misc,shape,ast,layout,img,math,home}; R=$(realpath "$R"); B=$R/bin
export DISPLAY=:5.0 HOME=$R/home XDG_CONFIG_HOME=$R/home/c XDG_STATE_HOME=$R/home/s XDG_CACHE_HOME=$R/home/k I R B T V H
python3 "$V/extract.py" "$T" "$H/small_diff.dats" "$B/small_diff.dats" || exit 1
# the harnesses only read the tree, so they compile side by side
printf '%s\n' "shape_golden conf_diff" "shape_golden small_diff" "shape_golden ast_edit" "shape_golden misc_diff" \
  "shape_golden shape_diff" "shape_golden img_diff" "edit_wrap_contracts math_diff" |
  xargs -P 7 -L 1 bash -c 'bash "$V/harness.sh" "$T" "$B" $0 $1 "$H" > "$B/$1.log" 2>&1 || { echo "ARAC DERLENMEDI: $1"; grep -E "error|undefined" "$B/$1.log" | head -5; exit 1; }' || exit 1
for f in "$I"/edits/*.txt; do sed "s#@IN@#$I#g" "$f" > "$R/in/edits/${f##*/}"; done
sed "s#@IN@#$I#g" "$I/imgcorpus/list.txt" > "$R/in/list.txt"
python3 "$V/layout_jobs.py" "$I" "$R/layout" || exit 1
cd "$T/build" || exit 1
run() { o=$1; shift; "$@" > "$o.out" 2> "$o.err"; }
F=$T/vendor/fonts; U=$T/vendor/unicode/18.0.0
M=$F/dejavu-sans-mono/DejaVuSansMono.ttf; N=$F/notonaskh-arabic/NotoNaskhArabic-Regular.ttf
E=$F/noto-emoji/NotoEmoji.ttf; P=$F/ibm-plex-mono; case_bin=$(ls "$T"/build/*case*.bin | head -1)
export M N E U; export -f run
shape() { k=$1; shift; run "$R/shape/$k" "$B/shape_diff" "$T/build" "$U" "$@" "$I/corpus/shape_lines.txt"; }
layout() { a=$1; cd "$I"; run "${a%.args}" "$T/build/layout_golden" "$T/build" "$U" "$M" "$N" "$M" "$E" $(tr '\n' ' ' < "$a"); }
export -f layout
# math logs its worker count: the reference was taken on two cores
run "$R/conf/conf" "$B/conf_diff" "$I/conf/conf.txt" & run "$R/conf/tables" "$B/conf_diff" tables &
run "$R/conf/search" "$B/conf_diff" search "$case_bin" "$I/conf/search.txt" &
run "$R/misc/tables" "$B/misc_diff" tables & run "$R/misc/merge" "$B/misc_diff" merge "$I/misc/merge.txt" &
run "$R/misc/names" "$B/misc_diff" names "$I/misc/names.txt" & run "$R/misc/parse" "$B/misc_diff" parse "$I/misc/keyseq.txt" &
run "$R/math/math" taskset -c "$(cores 0 2)" "$B/math_diff" "$I/math.txt" "$I/mvault" & run "$R/img/img" "$B/img_diff" "$R/in/list.txt" &
wait
shape dejavu "$M" "$N" "$M" "$E" & shape plexreg "$P/IBMPlexMono-Regular.ttf" "$N" "$M" "$E" &
shape plexlight "$P/IBMPlexMono-Light.ttf" "$M" "$N" "$E" & shape plexital "$P/IBMPlexMono-LightItalic.ttf" "$E" "$P/IBMPlexMono-SemiBold.ttf" "$N" &
shape naskhprimary "$N" "$M" "$M" "$E" &
wait
(echo units; ls "$I"/small/*.txt) | xargs -P 8 -I{} bash -c 'b=$(basename {} .txt); run "$R/small/$b" "$B/small_diff" {}'
ls "$R"/in/edits/script_*.txt | xargs -P 10 -I{} bash -c 'b=$(basename {} .txt); run "$R/ast/$b" "$B/ast_edit" {}'
ls "$R"/layout/*.args | xargs -P 10 -I{} bash -c 'layout {}'
python3 "$V/compare_refs.py" "$D" "$R" "$T"
