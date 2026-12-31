# The programs that make the Unicode tables run while the build does, on this machine: when the build is for another
# system (cmake/Windows.cmake, cmake/Android.cmake) they are a build of their own in tools/, for the backends that need
# no library.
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
