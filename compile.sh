#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = "-r" ] || [ "${1:-}" = "Release" ]; then
  BUILD_TYPE="Release"
elif [ "${1:-}" = "-d" ] || [ "${1:-}" = "Debug" ]; then
  BUILD_TYPE="Debug"
else
  echo "Usage: compile.sh -r|-d [gl|cpu|musl|dx] [x11|wayland|win|android] [--march <processor>] [anthracite args...]"
  echo "  -r, Release: Release build"
  echo "  -d, Debug:   Debug build"
  echo "  gl|cpu|dx:       what draws: OpenGL (default), the processor, DirectX 11"
  echo "  musl:            drawn by the processor, as one static file that needs no library (musl.nix)"
  echo "  x11|wayland|win: the window system (default x11)"
  echo "  dx|cpu win:      an .exe for Windows 10 and later, run here with Wine (windows.nix)"
  echo "  gl android:      an app for Android 8 and later (android.nix), put on the phone or emulator adb finds;"
  echo "                   ANTHRACITE_ANDROID=arm64-v8a (default, phones) | x86_64 (the emulator)"
  echo "  --march <name>:  the processor the Release build is for, a clang -march name (default: this machine's);"
  echo "                   a program for other machines too takes x86-64 (any) or x86-64-v3 (since 2013, faster), and"
  echo "                   carries its fonts and tables in itself"
  echo "  ANTHRACITE_CACHE_LINE=64|128|256: cache line of the target (default: this machine's)"
  exit 1
fi
shift

BACKEND=gl
WINDOW=x11
MUSL=OFF
case "${1:-}" in gl|cpu|dx) BACKEND="$1"; shift ;; musl) BACKEND=cpu; MUSL=ON; shift ;; esac
case "${1:-}" in x11|wayland) WINDOW="$1"; shift ;; win) WINDOW=win32; shift ;; android) WINDOW=android; shift ;; esac
MARCH=
case "${1:-}" in
  --march)
    [ -n "${2:-}" ] || { echo "compile.sh: --march needs the name of a processor, e.g. x86-64-v3" >&2; exit 1; }
    MARCH="$2"; shift 2 ;;
  --march=*)
    MARCH="${1#--march=}"; shift
    [ -n "$MARCH" ] || { echo "compile.sh: --march needs the name of a processor, e.g. x86-64-v3" >&2; exit 1; } ;;
esac
# Each choice keeps its own build directory; the usual one stays `build`.
BUILD=build
[ "$BACKEND+$WINDOW" = "gl+x11" ] || BUILD="build-$BACKEND-$WINDOW"
[ "$MUSL" = OFF ] || BUILD="build-musl-$WINDOW"
ABI=
if [ "$WINDOW" = android ]; then
  ABI="${ANTHRACITE_ANDROID:-arm64-v8a}"
  BUILD="build-android-app-$ABI"
fi

# The static build and the one for Windows have an environment of their own, which holds nothing of this machine's
# libraries.
in_environment() {
  if [ "$MUSL" = ON ]; then
    nix-shell --pure --keep TMPDIR musl.nix --argstr window "$WINDOW" --run "$(printf '%q ' "$@")"
  elif [ "$WINDOW" = win32 ]; then
    nix-shell windows.nix --run "$(printf '%q ' "$@")"
  elif [ "$WINDOW" = android ]; then
    nix-shell android.nix --argstr abi "$ABI" --run "$(printf '%q ' "$@")"
  else
    "$@"
  fi
}

if [ ! -d "${TMPDIR:-}" ]; then
  export TMPDIR=/tmp
fi

mkdir -p "$BUILD"
CACHE_FILE="$BUILD/CMakeCache.txt"
CACHE_LINE="${ANTHRACITE_CACHE_LINE:-}"
if [ ! -f "$CACHE_FILE" ] || ! grep -q "^CMAKE_BUILD_TYPE:STRING=${BUILD_TYPE}$" "$CACHE_FILE" \
  || ! grep -qx "ANTHRACITE_BACKEND:STRING=${BACKEND}" "$CACHE_FILE" \
  || ! grep -qx "ANTHRACITE_WINDOW:STRING=${WINDOW}" "$CACHE_FILE" \
  || ! grep -qx "ANTHRACITE_MUSL:BOOL=${MUSL}" "$CACHE_FILE" \
  || ! grep -qx "ANTHRACITE_CACHE_LINE:STRING=${CACHE_LINE}" "$CACHE_FILE" \
  || ! grep -qxF "ANTHRACITE_MARCH:STRING=${MARCH}" "$CACHE_FILE"; then
  in_environment cmake -S . -B "$BUILD" \
    -DANTHRACITE_BACKEND="${BACKEND}" \
    -DANTHRACITE_WINDOW="${WINDOW}" \
    -DANTHRACITE_MUSL="${MUSL}" \
    -DANTHRACITE_ANDROID="${ABI}" \
    -DCMAKE_BUILD_TYPE="${BUILD_TYPE}" \
    -DANTHRACITE_CACHE_LINE="${CACHE_LINE}" \
    -DANTHRACITE_MARCH="${MARCH}" \
    -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
fi
# Çekirdeklerin yarısı derlemeye ayrılır, makine boşta kalan yarıyla kullanılabilir.
# Bayraksız `--parallel` Make'e sınırsız iş verdiği için sayı açıkça verilir.
JOBS="${ANTHRACITE_JOBS:-$(( ($(nproc) + 1) / 2 ))}"
in_environment nice -n 10 cmake --build "$BUILD" --target anthracite --parallel "$JOBS"
if [ "$WINDOW" = win32 ]; then
  # A Windows of its own that stays between two runs, so that the settings do; the user's ~/.wine is left alone.
  mkdir -p .cache
  in_environment env WINEPREFIX="$PWD/.cache/wine" wine "./$BUILD/anthracite.exe" "$@"
  exit
fi
if [ "$WINDOW" = android ]; then
  in_environment android/build_apk.sh "$BUILD" "$ABI"
  ADB="${ANTHRACITE_SDK:-$HOME/.android}/platform-tools/adb"
  if [ "$("$ADB" get-state 2>/dev/null)" = device ]; then
    "$ADB" install -r "$BUILD/anthracite.apk"
    exec "$ADB" shell am start -n org.anthracite/.MainActivity
  fi
  echo "compile.sh: no device, or more than one: adb install -r $BUILD/anthracite.apk"
  exit
fi
exec "./$BUILD/anthracite" "$@"
