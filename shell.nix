{ pkgs ? import <nixpkgs> {} }:

pkgs.mkShell {
  hardeningDisable = [ "fortify" ];

  nativeBuildInputs = with pkgs; [
    cmake
    ats2
    clang
    lld
    # Performans: gperftools CPU profili (libprofiler.so, tools/performance/profile_diff.py),
    # ölçüm/özet betikleri; nm ve addr2line stdenv binutils'ten gelir.
    gperftools
    python3
  ];

  buildInputs = with pkgs; [
    libGL
    # OpenGL karesini Wayland penceresine veren tamponlar (src/surf_gl_wl)
    libgbm
    libx11
    libxext
  ];

  shellHook = ''
    export PATSHOME=$(ls -d ${pkgs.ats2}/lib/ats2-postiats-* 2>/dev/null | head -n 1)
    if [ -z "$PATSHOME" ]; then
      export PATSHOME=$(ls -d ${pkgs.ats2}/share/ats2-postiats-* 2>/dev/null | head -n 1)
    fi
    export PATSHOMERELOC=$PATSHOME

    export ANTHRACITE_LIBPROFILER=${pkgs.gperftools}/lib/libprofiler.so

    # NVIDIA'nın EGL'i GBM parçasını burada bulur; bu olmadan OpenGL + Wayland penceresi NVIDIA'da açılmaz.
    if [ -d /run/opengl-driver/share/egl/egl_external_platform.d ]; then
      export __EGL_EXTERNAL_PLATFORM_CONFIG_DIRS="''${__EGL_EXTERNAL_PLATFORM_CONFIG_DIRS:-/run/opengl-driver/share/egl/egl_external_platform.d}"
    fi

    unset NIX_ENFORCE_NO_NATIVE
    export NIX_HARDENING_ENABLE="''${NIX_HARDENING_ENABLE//fortify/}"

    echo "========================================="
    echo "ATS2 Geliştirme Ortamı Hazır."
    echo "Gerçek PATSHOME = $PATSHOME"
    patsopt --version
    echo "Clang:"
    clang --version | head -n 1
    echo "Debug:   ./compile.sh -d"
    echo "Release: ./compile.sh -r"
    echo "Profil:  \$ANTHRACITE_LIBPROFILER (testler yalnız DISPLAY=:5.0)"
    echo "========================================="
  '';
}
