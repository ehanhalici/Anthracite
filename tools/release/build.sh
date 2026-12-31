#!/usr/bin/env bash
# Builds one program that is published, for any machine of its kind, and leaves it stripped in <out>/<name>/.
# usage: build.sh <gl-x11|gl-wayland|cpu-x11|cpu-wayland|dx-win|cpu-win|android> <out>
#   ANTHRACITE_JOBS  how many compilers run at once (default 4)
#   ANTHRACITE_KEY   for android: the directory of the key it is signed with (android/build_apk.sh)
# The build directory is build-release-<name> in the tree this script is in: a clean checkout of the commit that is published.
set -euo pipefail
cd "$(dirname "$0")/../.."
name=$1
mkdir -p "$2/$name"
out=$(cd "$2/$name" && pwd)
build=build-release-$name
backend=${name%-*} window=${name#*-} musl=OFF abi= march=x86-64 shell=(nix-shell shell.nix) program=anthracite
case $name in
  gl-x11|gl-wayland) ;;
  cpu-x11|cpu-wayland) musl=ON shell=(nix-shell --pure --keep TMPDIR musl.nix --argstr window "$window") ;;
  dx-win|cpu-win) window=win32 shell=(nix-shell windows.nix) program=anthracite.exe ;;
  android)
    [ -n "${ANTHRACITE_KEY:-}" ] || { echo "build.sh: ANTHRACITE_KEY yok" >&2; exit 1; }
    backend=gl window=android abi=arm64-v8a march= shell=(nix-shell android.nix --argstr abi "$abi") ;;
  *) echo "build.sh: bilinmeyen ad: $name" >&2; exit 1 ;;
esac
configure=(cmake -S . -B "$build" -DCMAKE_BUILD_TYPE=Release -DANTHRACITE_BACKEND="$backend" -DANTHRACITE_WINDOW="$window"
  -DANTHRACITE_MUSL=$musl -DANTHRACITE_ANDROID="$abi" -DANTHRACITE_CACHE_LINE=64 -DANTHRACITE_MARCH="$march"
  -DCMAKE_SKIP_RPATH=ON)
compile=(cmake --build "$build" --target anthracite --parallel "${ANTHRACITE_JOBS:-4}")
# The linker of nixpkgs writes the places of its libraries into the program; elsewhere they do not exist.
plain=
if [ "${name%-*}" = gl ]; then
  plain='export NIX_DONT_SET_RPATH=1 NIX_DONT_SET_RPATH_x86_64_unknown_linux_gnu=1
    for v in $(compgen -v | grep "^NIX_LDFLAGS"); do export $v="$(sed -E "s/-rpath +[^ ]+//g" <<<"${!v}")"; done;'
fi
"${shell[@]}" --run "$plain $(printf '%q ' "${configure[@]}") && $(printf '%q ' "${compile[@]}")"
if [ "$name" = android ]; then
  "${shell[@]}" --run "$(printf '%q ' android/build_apk.sh "$build" "$abi")"
  cp "$build/anthracite.apk" "$out/"
  exit
fi
cp "$build/$program" "$out/"
nix-shell windows.nix --run "llvm-strip --strip-all $(printf %q "$out/$program")"
if [ "${name%-*}" = gl ]; then
  nix-shell -p patchelf --run "patchelf --remove-rpath --set-interpreter /lib64/ld-linux-x86-64.so.2 $(printf %q "$out/$program")"
fi
# No path of this machine may be left in it. The static libX11 names its data directories, which it does without.
left=$(grep -aoE '(/nix/store|/tmp/nix-shell)[^[:cntrl:]]{0,120}' "$out/$program" |
  grep -vE '^/nix/store/[a-z0-9]+-libx11-static-[^/]+/(lib|share)/X11/(locale|XErrorDB|XKeysymDB)$' || true)
left+=$(grep -aoF -e "$PWD" -e "$HOME" "$out/$program" || true)
if [ -n "$left" ]; then
  printf 'build.sh: %s bu makinenin yollarını taşıyor:\n%s\n' "$name" "$left" >&2
  exit 1
fi
