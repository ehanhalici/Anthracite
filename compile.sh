#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

if [ "${1:-}" = "-r" ] || [ "${1:-}" = "Release" ]; then
  BUILD_TYPE="Release"
elif [ "${1:-}" = "-d" ] || [ "${1:-}" = "Debug" ]; then
  BUILD_TYPE="Debug"
else
  echo "Usage: compile.sh [-r|-d|Release|Debug] [anthracite args...]"
  echo "  -r, Release: Release build"
  echo "  -d, Debug:   Debug build"
  echo "  ANTHRACITE_CACHE_LINE=64|128|256: cache line of the target (default: this machine's)"
  echo "  ANTHRACITE_MARCH=<name>: clang -march of the Release build, e.g. x86-64-v3 (default: native)"
  exit 1
fi
shift

if [ ! -d "${TMPDIR:-}" ]; then
  export TMPDIR=/tmp
fi

mkdir -p build
CACHE_FILE="build/CMakeCache.txt"
CACHE_LINE="${ANTHRACITE_CACHE_LINE:-}"
MARCH="${ANTHRACITE_MARCH:-}"
if [ ! -f "$CACHE_FILE" ] || ! grep -q "^CMAKE_BUILD_TYPE:STRING=${BUILD_TYPE}$" "$CACHE_FILE" \
  || ! grep -qx "ANTHRACITE_CACHE_LINE:STRING=${CACHE_LINE}" "$CACHE_FILE" \
  || ! grep -qxF "ANTHRACITE_MARCH:STRING=${MARCH}" "$CACHE_FILE"; then
  cmake -S . -B build \
    -DCMAKE_BUILD_TYPE="${BUILD_TYPE}" \
    -DANTHRACITE_CACHE_LINE="${CACHE_LINE}" \
    -DANTHRACITE_MARCH="${MARCH}" \
    -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
fi
# Çekirdeklerin yarısı derlemeye ayrılır, makine boşta kalan yarıyla kullanılabilir.
# Bayraksız `--parallel` Make'e sınırsız iş verdiği için sayı açıkça verilir.
JOBS="${ANTHRACITE_JOBS:-$(( ($(nproc) + 1) / 2 ))}"
nice -n 10 cmake --build build --target anthracite --parallel "$JOBS"
exec ./build/anthracite "$@"
