# The cache line the runtime kernel lays its locks and per-thread structures out on
# (ANTH_CACHE_LINE, src/core_runtime/kernel/kernel.cats). Every C unit gets the same value: two
# units with different ones would disagree on where the cells lie. 64, 128 or 256 bytes.
#   -DANTHRACITE_CACHE_LINE=<n>   the value; empty or absent: read from this machine, or 64 when the
#   build is for another processor (ANTHRACITE_MARCH, cmake/TargetCpu.cmake; cross compiling)
# What was read is never written to the cache, so the next configuration reads it again.
set(ANTHRACITE_CACHE_LINE "" CACHE STRING "Önbellek satırı (bayt): 64, 128 ya da 256; boşsa derleyen işlemciden okunur")
set(ANTHRACITE_CACHE_LINES "^(64|128|256)$")

# The L1 data cache line of the building machine, or an empty string.
function(anthracite_read_cache_line out)
  execute_process(COMMAND getconf LEVEL1_DCACHE_LINESIZE
    OUTPUT_VARIABLE line OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET RESULT_VARIABLE status)
  set(sysfs "/sys/devices/system/cpu/cpu0/cache/index0/coherency_line_size")
  if((NOT status EQUAL 0 OR NOT line MATCHES "^[1-9][0-9]*$") AND EXISTS "${sysfs}")
    file(READ "${sysfs}" line)
    string(STRIP "${line}" line)
  endif()
  if(NOT line MATCHES "^[1-9][0-9]*$")
    set(line "")
  endif()
  set(${out} "${line}" PARENT_SCOPE)
endfunction()

set(ANTHRACITE_CACHE_LINE_VALUE 64)
if(NOT "${ANTHRACITE_CACHE_LINE}" STREQUAL "")
  if(NOT ANTHRACITE_CACHE_LINE MATCHES "${ANTHRACITE_CACHE_LINES}")
    message(FATAL_ERROR "ANTHRACITE_CACHE_LINE=${ANTHRACITE_CACHE_LINE} geçersiz: 64, 128 ya da 256 olmalı")
  endif()
  set(ANTHRACITE_CACHE_LINE_VALUE "${ANTHRACITE_CACHE_LINE}")
  set(ANTHRACITE_CACHE_LINE_SOURCE "parametre")
elseif(CMAKE_CROSSCOMPILING)
  set(ANTHRACITE_CACHE_LINE_SOURCE "varsayılan, çapraz derleme")
elseif(NOT ANTHRACITE_MARCH_VALUE STREQUAL "native")
  set(ANTHRACITE_CACHE_LINE_SOURCE "varsayılan, hedef işlemci ${ANTHRACITE_MARCH_VALUE}")
else()
  anthracite_read_cache_line(ANTHRACITE_CACHE_LINE_READ)
  if(ANTHRACITE_CACHE_LINE_READ MATCHES "${ANTHRACITE_CACHE_LINES}")
    set(ANTHRACITE_CACHE_LINE_VALUE "${ANTHRACITE_CACHE_LINE_READ}")
    set(ANTHRACITE_CACHE_LINE_SOURCE "işlemci")
  elseif(ANTHRACITE_CACHE_LINE_READ STREQUAL "")
    set(ANTHRACITE_CACHE_LINE_SOURCE "varsayılan, işlemciden okunamadı")
  elseif(ANTHRACITE_CACHE_LINE_READ LESS 64)
    # A lock and the cells it protects take up to 56 bytes: they do not fit a smaller line.
    set(ANTHRACITE_CACHE_LINE_SOURCE "işlemci ${ANTHRACITE_CACHE_LINE_READ} dedi, 64'e yükseltildi")
  else()
    set(ANTHRACITE_CACHE_LINE_SOURCE "varsayılan, işlemcinin söylediği ${ANTHRACITE_CACHE_LINE_READ} desteklenmiyor")
  endif()
endif()
message(STATUS "Önbellek satırı: ${ANTHRACITE_CACHE_LINE_VALUE} bayt (kaynak: ${ANTHRACITE_CACHE_LINE_SOURCE})")
add_compile_definitions(ANTH_CACHE_LINE=${ANTHRACITE_CACHE_LINE_VALUE})
