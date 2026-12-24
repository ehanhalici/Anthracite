# ANTHRACITE_MUSL=ON: every program of the build is one static file over musl, without a loader and without a library
# of the system it runs on, and anthracite carries the files it reads at start (cmake/EmbeddedFonts.cmake). Included
# before project(), after the C flags are set. The environment is the shell of musl.nix:
#   ANTHRACITE_SYSROOT          musl with the headers of Linux and, for an X11 window, the static libraries of X11
#   ANTHRACITE_CLANG_RESOURCES  the headers of clang itself
#   ANTHRACITE_LIBGCC           the small functions a compiler calls for (libxcb is compiled with gcc)
if(NOT ANTHRACITE_BACKEND STREQUAL "cpu")
  message(FATAL_ERROR "ANTHRACITE_MUSL yalnız ANTHRACITE_BACKEND=cpu ile olur: ekran kartının sürücüsü çalışırken yüklenir")
endif()
foreach(name ANTHRACITE_SYSROOT ANTHRACITE_CLANG_RESOURCES ANTHRACITE_LIBGCC)
  if("$ENV{${name}}" STREQUAL "")
    message(FATAL_ERROR "${name} tanımlı değil: musl.nix kabuğunda derleyin (./compile.sh -r musl)")
  endif()
  set(${name} "$ENV{${name}}")
endforeach()

# Headers and libraries come from the sysroot alone: those of the building machine are on no search path.
string(PREPEND CMAKE_C_FLAGS
  "--target=x86_64-unknown-linux-musl -resource-dir ${ANTHRACITE_CLANG_RESOURCES} -nostdlibinc -isystem ${ANTHRACITE_SYSROOT}/include ")
# A line of the log names the generated file alone, not the directory it was built in.
string(APPEND CMAKE_C_FLAGS " -fmacro-prefix-map=${CMAKE_BINARY_DIR}/=")
# The compiler check of project() links nothing: a program is linked by the rule below alone.
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
set(library "${ANTHRACITE_SYSROOT}/lib")
set(ANTHRACITE_MUSL_LINK
  "<CMAKE_C_COMPILER> <FLAGS> -static -nostdlib -fuse-ld=lld ${library}/crt1.o ${library}/crti.o <LINK_FLAGS> <OBJECTS> -o <TARGET> -L${library} <LINK_LIBRARIES> ${library}/libc.a ${ANTHRACITE_LIBGCC} ${library}/crtn.o")

# The archives of the window system, a user before what it uses.
set(ANTHRACITE_MUSL_X11 "")
if(ANTHRACITE_WINDOW STREQUAL "x11")
  foreach(name X11 xcb Xau Xdmcp)
    list(APPEND ANTHRACITE_MUSL_X11 "${library}/lib${name}.a")
  endforeach()
elseif(EXISTS "${library}/libX11.a")
  message(FATAL_ERROR "Bu kabukta X11 var: nix-shell musl.nix --argstr window ${ANTHRACITE_WINDOW}")
endif()
