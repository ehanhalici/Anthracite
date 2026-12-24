# ANTHRACITE_WINDOW=win32: every program of the build is one .exe for Windows 10 and later (x86-64), made on Linux. It
# needs no library but those Windows has, and anthracite.exe carries the files it reads at start
# (cmake/EmbeddedFonts.cmake). Included before project(), after the C flags are set. The environment is the shell of
# windows.nix:
#   ANTHRACITE_WIN_CLANG        clang without the wrapper of nixpkgs, which adds the headers of this machine
#   ANTHRACITE_CLANG_RESOURCES  the headers of clang itself
#   ANTHRACITE_MINGW_INCLUDE    the headers of Windows and of its C library (UCRT)
#   ANTHRACITE_MINGW_LIB        the import libraries, and what runs before main
#   ANTHRACITE_WIN_RUNTIME      the C of ATS2 with a size_t of 64 bits: here a long has 32
foreach(name ANTHRACITE_WIN_CLANG ANTHRACITE_CLANG_RESOURCES ANTHRACITE_MINGW_INCLUDE ANTHRACITE_MINGW_LIB
    ANTHRACITE_WIN_RUNTIME)
  if("$ENV{${name}}" STREQUAL "")
    message(FATAL_ERROR "${name} tanımlı değil: windows.nix kabuğunda derleyin (./compile.sh -r dx win)")
  endif()
  set(${name} "$ENV{${name}}")
endforeach()
if(ANTHRACITE_SANITIZERS OR ANTHRACITE_TSAN)
  message(FATAL_ERROR "Denetçili derleme Windows için yok: denetçilerin kitaplığı bu ortamda bulunmuyor")
endif()

set(CMAKE_C_COMPILER "${ANTHRACITE_WIN_CLANG}" CACHE FILEPATH "clang" FORCE)
# windows.h: the calls of Windows 10 alone, the wide ones, and without the parts nobody here asks for. The C library's
# functions keep their names: a warning that Microsoft would rather see others says nothing about this program.
set(ANTHRACITE_WINDOWS_TARGET
  "--target=x86_64-w64-mingw32 -resource-dir ${ANTHRACITE_CLANG_RESOURCES} -nostdlibinc -isystem ${ANTHRACITE_MINGW_INCLUDE}")
# COBJMACROS and WIDL_C_INLINE_WRAPPERS make the calls of COM C functions whose types can be checked.
set(ANTHRACITE_WINDOWS_HEADERS
  "-D_UCRT -D_WIN32_WINNT=0x0A00 -DUNICODE -D_UNICODE -DWIN32_LEAN_AND_MEAN -DNOMINMAX -DCOBJMACROS -DWIDL_C_INLINE_WRAPPERS")
# The type names of POSIX in the prelude of ATS2 (libats/libc/CATS/sys/types.cats), which the program does not use, and
# malloc.h, whose alloca is a macro where the runtime of ATS2 declares a function.
string(APPEND ANTHRACITE_WINDOWS_HEADERS " -Duid_t=int -Dgid_t=int -D_MALLOC_H_")
string(PREPEND CMAKE_C_FLAGS "${ANTHRACITE_WINDOWS_TARGET} ")
string(APPEND CMAKE_C_FLAGS " ${ANTHRACITE_WINDOWS_HEADERS}")
# A line of the log names the generated file alone, not the directory it was built in.
string(APPEND CMAKE_C_FLAGS " -fmacro-prefix-map=${CMAKE_BINARY_DIR}/=")
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
# For the check of the C declarations (tools/lint/c_bindings.py).
string(REPLACE " " "\n" target "${ANTHRACITE_WINDOWS_TARGET} ${ANTHRACITE_WINDOWS_HEADERS}")
file(WRITE "${CMAKE_BINARY_DIR}/c_target.txt" "${ANTHRACITE_WIN_CLANG}\n${ANTHRACITE_WIN_RUNTIME}\n${target}\n")

set(stack_check "${CMAKE_BINARY_DIR}/libchkstk.a")
execute_process(COMMAND llvm-dlltool -m i386:x86-64 -d "${CMAKE_SOURCE_DIR}/cmake/chkstk.def" -l "${stack_check}"
  RESULT_VARIABLE status)
if(NOT status EQUAL 0)
  message(FATAL_ERROR "llvm-dlltool ${stack_check} üretemedi")
endif()

# A test that is a program itself is started with Wine; a test that starts one is told of it.
set(CMAKE_CROSSCOMPILING_EMULATOR "$ENV{ANTHRACITE_WINE}")
# No console opens beside the window; a program started from one, or by a test, still writes to it.
set(ANTHRACITE_WINDOWS_LINK
  "<CMAKE_C_COMPILER> <FLAGS> -nostdlib -fuse-ld=lld -Wl,--subsystem,windows ${ANTHRACITE_MINGW_LIB}/crt2.o <LINK_FLAGS> <OBJECTS> -o <TARGET> -L${ANTHRACITE_MINGW_LIB} <LINK_LIBRARIES> -lmingw32 -lmingwex -lucrt ${stack_check} -lkernel32 -luser32")

# The programs that make the Unicode tables run while the build does, on this machine: a build of their own in tools/,
# for the backends that need no library.
set(ANTHRACITE_DATA_TOOLS unicode_compile property_compile script_compile normalization_compile)
set(tool_files ${ANTHRACITE_DATA_TOOLS})
list(TRANSFORM tool_files PREPEND "${CMAKE_BINARY_DIR}/tools/")
macro(anthracite_data_tools)
  set(ANTHRACITE_TOOL_DIR "${CMAKE_BINARY_DIR}/tools/")
  add_custom_target(data_tools
    COMMAND "${CMAKE_COMMAND}" -S "${CMAKE_SOURCE_DIR}" -B "${CMAKE_BINARY_DIR}/tools"
      -DANTHRACITE_BACKEND=cpu -DANTHRACITE_WINDOW=wayland -DCMAKE_BUILD_TYPE=Release > "${CMAKE_BINARY_DIR}/tools.log"
    COMMAND "${CMAKE_COMMAND}" --build "${CMAKE_BINARY_DIR}/tools" --parallel 4 --target ${ANTHRACITE_DATA_TOOLS}
      >> "${CMAKE_BINARY_DIR}/tools.log"
    BYPRODUCTS ${tool_files}
    COMMENT "Unicode tablolarını üreten programlar (${CMAKE_BINARY_DIR}/tools.log)"
    VERBATIM)
endmacro()
