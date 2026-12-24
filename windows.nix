# Windows 10+ (x86-64) programını Linux'ta derleyen ve Wine ile sınayan ortam (ANTHRACITE_WINDOW=win32, cmake/Windows.cmake).
#   ./compile.sh -r [dx|cpu] win     bu kabuğu kendisi açar
#
# Programı derleyen sarmalanmamış clang (ANTHRACITE_WIN_CLANG), bağlayan lld'dir: nixpkgs'in sarmalayıcısı glibc'nin
# başlıklarını ekler. PATH'teki sarmalanmış clang yalnız derleme sürerken bu makinede koşan araçlar içindir.
{ pkgs ? import <nixpkgs> {} }:
let
  mingw = pkgs.pkgsCross.mingwW64.windows;
  clang = pkgs.llvmPackages.clang-unwrapped;
  # ATS2'nin çalışma zamanı size_t'yi `unsigned long` sayar; Windows'ta o 32 bittir. Başlığın iki satırı C'nin kendi
  # size_t ve ptrdiff_t'sine çevrilir, gerisi olduğu gibi bağlanır.
  runtime = pkgs.runCommand "anthracite-ats-runtime-win64" {} ''
    mkdir -p $out/ccomp/runtime
    ln -s ${pkgs.ats2}/lib/ats2-postiats-*/ccomp/runtime/* $out/ccomp/runtime/
    types=$out/ccomp/runtime/pats_ccomp_typedefs.h
    src=$(readlink $types)
    rm $types
    sed -e 's/^typedef atstype_lint atstype_ssize ;$/typedef __PTRDIFF_TYPE__ atstype_ssize ;/' \
        -e 's/^typedef atstype_ulint atstype_size ;$/typedef __SIZE_TYPE__ atstype_size ;/' $src > $types
    [ "$(diff $src $types | grep -c '^>')" = 2 ]
    for part in ${pkgs.ats2}/lib/ats2-postiats-*/*; do
      [ "$(basename $part)" = ccomp ] || ln -s $part $out/
    done
  '';
in
pkgs.mkShellNoCC {
  nativeBuildInputs = with pkgs; [ cmake ats2 pkgs.clang lld llvmPackages.bintools-unwrapped python3 wine64 xdotool ];
  ANTHRACITE_WIN_CLANG = "${clang}/bin/clang";
  ANTHRACITE_CLANG_RESOURCES = "${pkgs.lib.getLib clang}/lib/clang/${pkgs.lib.versions.major clang.version}";
  ANTHRACITE_MINGW_INCLUDE = "${mingw.mingw_w64_headers}/include";
  ANTHRACITE_MINGW_LIB = "${mingw.mingw_w64}/lib";
  ANTHRACITE_WIN_RUNTIME = "${runtime}";
  ANTHRACITE_WINE = "${pkgs.wine64}/bin/wine";
  # Direct3D 11'i Vulkan ile gerçekleyen DLL'ler; yerleri yalnız paketin kurulum betiğinde yazılıdır.
  shellHook = ''
    export PATSHOME=$(ls -d ${pkgs.ats2}/lib/ats2-postiats-* 2>/dev/null | head -n 1)
    export PATSHOMERELOC=$PATSHOME
    export ANTHRACITE_DXVK="$(sed -n 's/^ *dxvk64_dir=//p' ${pkgs.dxvk}/bin/setup_dxvk.sh)"
    # Kullanıcının ~/.wine'ına hiçbir zaman dokunulmaz: her kabuk kendi Windows'unu açar ve onunla birlikte gider. Wine
    # masaüstünün menüsüne ve dosya türlerine de bir şey yazmaz, iletileri programınkilere karışmaz.
    export WINEPREFIX="$(mktemp -d)/wine" WINEDEBUG="''${WINEDEBUG:--all}"
    export WINEDLLOVERRIDES="mscoree,mshtml=;winemenubuilder.exe=d"
  '';
}
