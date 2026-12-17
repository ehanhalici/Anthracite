#!/bin/bash
# harness.sh TREE OUT BASE NAME HARNESS : compile HARNESS/NAME.dats against the built TREE, with the flags and
# objects of the test BASE; binary -> OUT/NAME. Run inside nix-shell.
set -e
T=$1; O=$2; B=$3; n=$4; H=$5; G=CMakeFiles/$B.dir
src=$H/$n.dats; [ -f "$O/$n.dats" ] && src=$O/$n.dats   # a source made by extract.py
cd "$T/build"
patsopt -IATS "$T/src" -IATS "$T/tests" -IATS "$H" -IATS "$O" -o "$O/${n}_dats.c" -d "$src"
flags() { grep "^$1" "$G/flags.make" | cut -d= -f2-; }
eval clang "$(flags C_DEFINES) $(flags C_INCLUDES) $(flags C_FLAGS)" "-I$H" -DATS_MEMALLOC_LIBC -c "$O/${n}_dats.c" -o "$O/$n.o"
sed "s#$G/${B}_dats.c.o#$O/$n.o#" "$G/objects1.rsp" > "$O/$n.rsp"
eval "$(sed -e 's#-Xlinker --dependency-file=[^ ]*##' -e "s#@$G/objects1.rsp#@$O/$n.rsp#" -e "s#-o $B#-o $O/$n#" "$G/link.txt")"
