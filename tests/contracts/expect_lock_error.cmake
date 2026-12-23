# A cell of the runtime kernel that a lock protects is out of reach without the lock: the case file
# includes the kernel source and breaks one rule in its rejected_* function; it must be rejected
# there, for the stated reason, and the kernel source itself must typecheck. The renderer's open clip
# (clip_reject_*) is a linear permission of the same kind and is checked the same way.
# A case that names something out of its scope fails before the types are looked at, so no tool that
# reads every .dats could read it: it is a .dats.in, copied to the build directory to be tried.
#   -DPATSOPT=... -DSOURCE_DIR=... -DBINARY_DIR=... -DCASE=lock_reject_ring_unlocked
#   -DEXPECT=<regex of the message>
set(source "${SOURCE_DIR}/tests/runtime/${CASE}.dats")
if(EXISTS "${source}.in")
  configure_file("${source}.in" "${BINARY_DIR}/${CASE}.dats" COPYONLY)
  set(source "${BINARY_DIR}/${CASE}.dats")
endif()
execute_process(COMMAND "${PATSOPT}" -tc -IATS "${SOURCE_DIR}/src" -d "${source}"
  RESULT_VARIABLE RESULT OUTPUT_VARIABLE OUTPUT ERROR_VARIABLE ERROR)
if(RESULT EQUAL 0)
  message(FATAL_ERROR "${CASE}: a use against the rules of the permission was accepted")
endif()
string(REPLACE ";" "," ERROR "${ERROR}")  # a semicolon would split the message as a CMake list
string(REGEX MATCHALL "[^\n]*: error\\([0-9]+\\)[^\n]*" errors "${ERROR}")
list(LENGTH errors count)
if(count EQUAL 0)
  message(FATAL_ERROR "${CASE}: no type error was reported: ${ERROR}")
endif()
foreach(line IN LISTS errors)
  if(NOT line MATCHES "/${CASE}\\.dats: ")
    message(FATAL_ERROR "${CASE}: an error outside the case file: ${line}")
  endif()
endforeach()
list(GET errors 0 first)
if(NOT first MATCHES "\\(line=([0-9]+), offs=[0-9]+\\) --[^\n]*error\\([23]\\): ${EXPECT}")
  message(FATAL_ERROR "${CASE}: rejected for another reason: ${first}")
endif()
set(error_line "${CMAKE_MATCH_1}")
file(READ "${source}" content)
string(FIND "${content}" "\nfn rejected_" at)
if(at EQUAL -1)
  message(FATAL_ERROR "${CASE}: no rejected_ function")
endif()
string(SUBSTRING "${content}" 0 ${at} before)
string(REGEX MATCHALL "\n" breaks "${before}")
list(LENGTH breaks function_line)
math(EXPR function_line "${function_line} + 2")
if(error_line LESS function_line)
  message(FATAL_ERROR "${CASE}: the error (line ${error_line}) is not in the rejected_ function")
endif()
message(STATUS "${CASE}: rejected at line ${error_line}: ${first}")
