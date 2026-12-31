# What the program draws with, which window system it opens its window in, and the operating system
# below: chosen here, when the program is built. A choice names directories of src/; the others are
# not compiled at all, so a running program has neither a branch nor an indirect call for them.
#
#   ANTHRACITE_BACKEND  gl | cpu | dx
#   ANTHRACITE_WINDOW   x11 | wayland | win32 | android
#   ANTHRACITE_MUSL     one static file, for cpu alone (cmake/Musl.cmake)
#
# Which state a shared face is made of (the `staload STATE` of src/gfx/gfx.sats, src/win/win.sats and
# the faces of src/os) follows the names ANTHRACITE_PATSOPT defines. OpenGL in an X11 window on Linux
# needs none, so a plain patsopt (the negative tests, the tools) sees that build.
set(ANTHRACITE_BACKEND "gl" CACHE STRING "gl | cpu | dx")
set(ANTHRACITE_WINDOW "x11" CACHE STRING "x11 | wayland | win32 | android")
set_property(CACHE ANTHRACITE_BACKEND PROPERTY STRINGS gl cpu dx)
set_property(CACHE ANTHRACITE_WINDOW PROPERTY STRINGS x11 wayland win32 android)

set(ANTHRACITE_BACKEND_DEFINES "")
if(ANTHRACITE_BACKEND STREQUAL "gl")
  set(ANTHRACITE_BACKEND_DIRS gfx_gpu gfx_gl)
elseif(ANTHRACITE_BACKEND STREQUAL "cpu")
  set(ANTHRACITE_BACKEND_DIRS gfx_cpu)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_GFX_CPU)
elseif(ANTHRACITE_BACKEND STREQUAL "dx")
  set(ANTHRACITE_BACKEND_DIRS gfx_gpu gfx_dx)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_GFX_DX)
else()
  message(FATAL_ERROR "ANTHRACITE_BACKEND gl, cpu ya da dx olmalı: ${ANTHRACITE_BACKEND}")
endif()

if(ANTHRACITE_WINDOW STREQUAL "x11")
  list(APPEND ANTHRACITE_BACKEND_DIRS win_x11 surf_${ANTHRACITE_BACKEND}_x11 os_posix os_linux os_desktop)
elseif(ANTHRACITE_WINDOW STREQUAL "wayland")
  list(APPEND ANTHRACITE_BACKEND_DIRS win_wl surf_${ANTHRACITE_BACKEND}_wl os_posix os_linux os_desktop)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_WIN_WL)
elseif(ANTHRACITE_WINDOW STREQUAL "win32")
  list(APPEND ANTHRACITE_BACKEND_DIRS win_win32 surf_${ANTHRACITE_BACKEND}_win32 os_win)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_WIN_WIN32 ANTHRACITE_OS_WIN)
elseif(ANTHRACITE_WINDOW STREQUAL "android")
  if(NOT ANTHRACITE_ANDROID)
    message(FATAL_ERROR "ANTHRACITE_WINDOW=android bir işlemci türü ister: -DANTHRACITE_ANDROID=arm64-v8a|x86_64")
  endif()
  list(APPEND ANTHRACITE_BACKEND_DIRS win_android surf_${ANTHRACITE_BACKEND}_android os_posix os_linux os_android)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_WIN_ANDROID)
else()
  message(FATAL_ERROR "ANTHRACITE_WINDOW x11, wayland, win32 ya da android olmalı: ${ANTHRACITE_WINDOW}")
endif()

if(ANTHRACITE_MUSL)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_MUSL)
endif()
if(ANTHRACITE_ANDROID)
  list(APPEND ANTHRACITE_BACKEND_DEFINES ANTHRACITE_ANDROID)
endif()

foreach(directory IN LISTS ANTHRACITE_BACKEND_DIRS)
  if(NOT IS_DIRECTORY "${CMAKE_SOURCE_DIR}/src/${directory}")
    message(FATAL_ERROR "${ANTHRACITE_BACKEND} + ${ANTHRACITE_WINDOW} derlenemez: src/${directory} yok")
  endif()
endforeach()

# For the gates that read a build directory (tools/lint/ats_modules.py built_backends).
list(JOIN ANTHRACITE_BACKEND_DIRS "\n" listed)
file(WRITE "${CMAKE_BINARY_DIR}/backend_dirs.txt" "${listed}\n")

# Removes from the list named by VARIABLE the files of the backend directories that were not chosen.
function(anthracite_chosen_sources VARIABLE)
  file(GLOB directories LIST_DIRECTORIES true RELATIVE "${CMAKE_SOURCE_DIR}/src"
    "${CMAKE_SOURCE_DIR}/src/gfx_*" "${CMAKE_SOURCE_DIR}/src/win_*"
    "${CMAKE_SOURCE_DIR}/src/surf_*" "${CMAKE_SOURCE_DIR}/src/os_*")
  list(REMOVE_ITEM directories ${ANTHRACITE_BACKEND_DIRS})
  set(kept ${${VARIABLE}})
  foreach(directory IN LISTS directories)
    list(FILTER kept EXCLUDE REGEX "^${CMAKE_SOURCE_DIR}/src/${directory}/")
  endforeach()
  set(${VARIABLE} ${kept} PARENT_SCOPE)
endfunction()

# What needs nothing of the program (the process, the log line), the backend's part of it and the common one: linked
# into every executable with the runtime kernel (cmake/ATSGenerated.cmake).
file(GLOB ANTHRACITE_BASE_SOURCES CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/os/base/*.dats")
# What a test that links single modules needs for os/files.sats.
set(ANTHRACITE_FILES_C_SOURCES
  "${CMAKE_CURRENT_BINARY_DIR}/answers_dats.c" "${CMAKE_CURRENT_BINARY_DIR}/tree_removal_dats.c"
  "${CMAKE_CURRENT_BINARY_DIR}/beside_names_dats.c")
if("os_win" IN_LIST ANTHRACITE_BACKEND_DIRS)
  list(APPEND ANTHRACITE_FILES_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/wide_dats.c")
endif()
foreach(directory IN LISTS ANTHRACITE_BACKEND_DIRS)
  file(GLOB base CONFIGURE_DEPENDS "${CMAKE_SOURCE_DIR}/src/${directory}/base/*.dats")
  list(APPEND ANTHRACITE_BASE_SOURCES ${base})
  file(GLOB files RELATIVE "${CMAKE_SOURCE_DIR}/src/${directory}" CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/src/${directory}/files_*.dats")
  foreach(file IN LISTS files)
    string(REPLACE ".dats" "_dats.c" generated "${file}")
    list(APPEND ANTHRACITE_FILES_C_SOURCES "${CMAKE_CURRENT_BINARY_DIR}/${generated}")
  endforeach()
endforeach()

# The compiler every ATS source goes through.
set(ANTHRACITE_PATSOPT patsopt)
foreach(name IN LISTS ANTHRACITE_BACKEND_DEFINES)
  list(APPEND ANTHRACITE_PATSOPT -DATS ${name})
endforeach()

# The system libraries of the choice. Every program that links src/ links this one target.
set(ANTHRACITE_PLATFORM_LIBRARIES "")
if(ANTHRACITE_MUSL)
  list(APPEND ANTHRACITE_PLATFORM_LIBRARIES ${ANTHRACITE_MUSL_X11})
elseif(ANTHRACITE_WINDOW STREQUAL "x11")
  find_package(X11 REQUIRED)
  include_directories(${X11_INCLUDE_DIR})
  list(APPEND ANTHRACITE_PLATFORM_LIBRARIES ${X11_LIBRARIES})
endif()
if(ANTHRACITE_BACKEND STREQUAL "gl" AND ANTHRACITE_WINDOW STREQUAL "wayland")
  # libOpenGL has the calls of libGL without GLX, which would bring the libraries of X11 along.
  add_definitions(-DGL_GLEXT_PROTOTYPES)
  find_package(OpenGL REQUIRED COMPONENTS OpenGL EGL)
  find_library(ANTHRACITE_GBM_LIBRARY gbm REQUIRED)
  find_path(ANTHRACITE_GBM_INCLUDE_DIR gbm.h REQUIRED)
  include_directories(${OPENGL_INCLUDE_DIR} ${OPENGL_EGL_INCLUDE_DIRS} ${ANTHRACITE_GBM_INCLUDE_DIR})
  list(APPEND ANTHRACITE_PLATFORM_LIBRARIES
    ${OPENGL_opengl_LIBRARY} ${OPENGL_egl_LIBRARY} ${ANTHRACITE_GBM_LIBRARY})
elseif(ANTHRACITE_WINDOW STREQUAL "android")
  list(APPEND ANTHRACITE_PLATFORM_LIBRARIES android EGL GLESv3)
elseif(ANTHRACITE_BACKEND STREQUAL "gl")
  add_definitions(-DGL_GLEXT_PROTOTYPES)
  set(OpenGL_GL_PREFERENCE LEGACY)
  find_package(OpenGL REQUIRED)
  if(OPENGL_gl_LIBRARY MATCHES "libOpenGL")
    get_filename_component(_gl_dir "${OPENGL_gl_LIBRARY}" DIRECTORY)
    if(EXISTS "${_gl_dir}/libGL.so")
      set(OPENGL_gl_LIBRARY "${_gl_dir}/libGL.so")
      set(OPENGL_LIBRARIES "${_gl_dir}/libGL.so")
    endif()
  endif()
  include_directories(${OPENGL_INCLUDE_DIR})
  list(APPEND ANTHRACITE_PLATFORM_LIBRARIES ${OPENGL_LIBRARIES})
endif()
if(ANTHRACITE_WINDOW STREQUAL "win32")
  # Import libraries: only a call that is made asks for the library behind it.
  list(APPEND ANTHRACITE_PLATFORM_LIBRARIES gdi32 shell32 ole32 advapi32 ntdll)
  if(ANTHRACITE_BACKEND STREQUAL "dx")
    list(APPEND ANTHRACITE_PLATFORM_LIBRARIES d3d11 dxgi dxguid d3dcompiler_47)
  endif()
endif()
add_library(anthracite_platform INTERFACE)
target_link_libraries(anthracite_platform INTERFACE ${ANTHRACITE_PLATFORM_LIBRARIES})
