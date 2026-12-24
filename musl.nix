# İşlemciyle çizen programı musl ile tek statik dosya olarak derleyen ortam (ANTHRACITE_MUSL=ON, cmake/Musl.cmake).
#   ./compile.sh -r musl [x11|wayland]     bu kabuğu kendisi açar
#
# Derleyici sarmalanmamış clang'dir: nixpkgs'in sarmalayıcısı glibc'nin başlıklarını ve klasörlerini kendisi ekler. Başlık
# ve kitaplık yalnız ANTHRACITE_SYSROOT'tan gelir; Wayland'da orada X11'den hiçbir şey yoktur.
{ pkgs ? import <nixpkgs> {}, window ? "x11" }:
assert window == "x11" || window == "wayland";
let
  static = pkgs.pkgsStatic;   # x86_64-unknown-linux-musl, yalnız .a
  clang = pkgs.llvmPackages.clang-unwrapped;
  x11 = pkgs.lib.optionals (window == "x11") (with static; [ xorgproto libx11 libxcb libxau libxdmcp ]);
  sysroot = pkgs.symlinkJoin {
    name = "anthracite-musl-sysroot-${window}";
    paths = pkgs.lib.concatMap (p: [ (pkgs.lib.getDev p) (pkgs.lib.getLib p) ]) ([ static.musl ] ++ x11);
  };
in
pkgs.mkShellNoCC {
  nativeBuildInputs = [ pkgs.cmake pkgs.ats2 clang pkgs.lld pkgs.llvmPackages.bintools-unwrapped pkgs.python3 ];
  ANTHRACITE_SYSROOT = "${sysroot}";
  # libxcb gcc ile derlenir ve onun küçük işlevlerini ister (__popcountdi2).
  ANTHRACITE_LIBGCC = "${static.stdenv.cc.cc}/lib/gcc/${static.stdenv.hostPlatform.config}/${static.stdenv.cc.cc.version}/libgcc.a";
  # clang'ın kendi başlıkları (stddef.h, stdarg.h ...)
  ANTHRACITE_CLANG_RESOURCES = "${pkgs.lib.getLib clang}/lib/clang/${pkgs.lib.versions.major clang.version}";
  shellHook = ''
    export PATSHOME=$(ls -d ${pkgs.ats2}/lib/ats2-postiats-* 2>/dev/null | head -n 1)
    export PATSHOMERELOC=$PATSHOME
  '';
}
