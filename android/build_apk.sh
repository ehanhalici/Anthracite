#!/bin/sh
# Packs the program of a build directory (ANTHRACITE_WINDOW=android) and the Java side into one APK, signed with the key
# every SDK makes for trying programs out. Run in the shell of android.nix.
# usage: build_apk.sh <build directory> <arm64-v8a|x86_64>
#   ANTHRACITE_SDK  the Android SDK with build-tools and a platform (default ~/.android)
set -eu
here=$(cd "$(dirname "$0")" && pwd)
build=$(cd "$1" && pwd)
abi=$2
sdk=${ANTHRACITE_SDK:-$HOME/.android}
tools=$sdk/build-tools/36.1.0
platform=$sdk/platforms/android-34/android.jar
for needed in "$tools/aapt2" "$platform" "$build/libanthracite.so"; do
  [ -e "$needed" ] || { echo "build_apk.sh: yok: $needed" >&2; exit 1; }
done

work=$build/apk
rm -rf "$work"
mkdir -p "$work/classes" "$work/lib/$abi"
javac -Xlint:all,-deprecation -Werror --release 8 -classpath "$platform" -d "$work/classes" "$here"/java/org/anthracite/*.java 2>"$work/javac.log" \
  || { cat "$work/javac.log" >&2; exit 1; }
"$tools/d8" --release --min-api 26 --lib "$platform" --output "$work" "$work"/classes/org/anthracite/*.class
"$tools/aapt2" link -o "$work/bare.apk" -I "$platform" --manifest "$here/AndroidManifest.xml" \
  --min-sdk-version 26 --target-sdk-version 34 --version-code 1 --version-name 0.1 --debug-mode
llvm-strip --strip-unneeded -o "$work/lib/$abi/libanthracite.so" "$build/libanthracite.so"
# The library stays as it is in the file: Android maps it from there.
python3 - "$work" "$abi" <<'PY'
import sys, zipfile
work, abi = sys.argv[1:]
with zipfile.ZipFile(f"{work}/bare.apk", "a") as apk:
    apk.write(f"{work}/classes.dex", "classes.dex", zipfile.ZIP_DEFLATED)
    apk.write(f"{work}/lib/{abi}/libanthracite.so", f"lib/{abi}/libanthracite.so", zipfile.ZIP_STORED)
PY
"$tools/zipalign" -f -P 16 4 "$work/bare.apk" "$work/aligned.apk"
"$tools/apksigner" sign --ks "$sdk/debug.keystore" --ks-pass pass:android --out "$build/anthracite.apk" "$work/aligned.apk"
echo "$build/anthracite.apk"
