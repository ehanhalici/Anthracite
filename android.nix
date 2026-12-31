# Android'in C kitaplığıyla (bionic) derleyen ortam (ANTHRACITE_ANDROID=arm64-v8a|x86_64, cmake/Android.cmake).
#
# Programı derleyen NDK'nin clang'idir. PATH'teki clang yalnız derleme sürerken bu makinede koşan araçlar içindir.
# APK'yı android/build_apk.sh paketler: derleyicisi buradaki JDK, araçları ANTHRACITE_SDK klasöründeki (kendiliğinden
# ~/.android) SDK'nındır.
#
# SDK'nın lisansı (https://developer.android.com/studio/terms) kabul edilmiş olmalıdır.
{ pkgs ? import <nixpkgs> { config = { allowUnfree = true; android_sdk.accept_license = true; }; }, abi ? "arm64-v8a" }:
assert abi == "arm64-v8a" || abi == "x86_64";
let
  ndkVersion = "28.2.13676358";
  android = pkgs.androidenv.composeAndroidPackages { includeNDK = true; ndkVersions = [ ndkVersion ]; };
in
pkgs.mkShellNoCC {
  nativeBuildInputs = with pkgs; [ cmake ats2 clang lld llvmPackages.bintools-unwrapped python3 jdk17_headless ];
  ANTHRACITE_NDK = "${android.ndk-bundle}/libexec/android-sdk/ndk/${ndkVersion}/toolchains/llvm/prebuilt/linux-x86_64";
  # arm64 programını bu makinede çalıştıran; x86_64 programı kendisi çalışır.
  ANTHRACITE_ANDROID_RUN = pkgs.lib.optionalString (abi == "arm64-v8a") "${pkgs.qemu-user}/bin/qemu-aarch64";
  shellHook = ''
    export PATSHOME=$(ls -d ${pkgs.ats2}/lib/ats2-postiats-* 2>/dev/null | head -n 1)
    export PATSHOMERELOC=$PATSHOME
  '';
}
