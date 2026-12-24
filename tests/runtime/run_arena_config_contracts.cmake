# Runs arena_config_contracts once per mode and environment (the arena opens once per
# process) and checks what each environment did to the arena. Every run starts with the
# three variables unset, so the caller's environment never leaks in. PREFAULTS: 1 where the system can be asked for the
# pages ahead of their use (os/memory.sats memory_make_resident), 0 on Windows.
set(arena_variables ANTHRACITE_ARENA ANTHRACITE_ARENA_MAX ANTHRACITE_ARENA_NO_PREFAULT)

# run(<name> <mode> [VAR=value ...]): output in run_output, failure when the run itself fails.
function(run name mode)
  set(unset_args "")
  foreach(variable IN LISTS arena_variables)
    list(APPEND unset_args "--unset=${variable}")
  endforeach()
  execute_process(COMMAND "${CMAKE_COMMAND}" -E env ${unset_args} ${ARGN} "${EXECUTABLE}" "${mode}"
    RESULT_VARIABLE result OUTPUT_VARIABLE output ERROR_VARIABLE diagnostics TIMEOUT 60)
  if(NOT result EQUAL 0 OR NOT output MATCHES "event=arena_config_contracts mode=${mode} errors=0")
    message(FATAL_ERROR "${name}: arena_config_contracts ${mode} failed (${result}): ${output}\n${diagnostics}")
  endif()
  set(run_output "${output}" PARENT_SCOPE)
endfunction()

function(expect name pattern)
  if(NOT run_output MATCHES "${pattern}")
    message(FATAL_ERROR "${name}: expected '${pattern}' in: ${run_output}")
  endif()
endfunction()

function(expect_not name pattern)
  if(run_output MATCHES "${pattern}")
    message(FATAL_ERROR "${name}: did not expect '${pattern}' in: ${run_output}")
  endif()
endfunction()

function(expect_once name line)
  string(REGEX MATCHALL "${line}" found "${run_output}")
  list(LENGTH found count)
  if(NOT count EQUAL 1)
    message(FATAL_ERROR "${name}: expected one '${line}', got ${count}: ${run_output}")
  endif()
endfunction()

# enabled = false opens the arena on libc; a later configuration is refused.
run(disabled disabled)
# A configuration after the first allocation is refused visibly and not used.
run(late late ANTHRACITE_ARENA=0)
expect_once(late "event=arena_config status=rejected reason=already_started fallback=arena_defaults")

# Nothing set: on, automatic reservation, prefault; no rejection.
run(unset env)
expect(unset "opened=1 config_enabled=1 config_cap=0 config_prefault=1 enabled=1 reserved=[1-9][0-9]* prefaulted=${PREFAULTS}")
expect_not(unset "status=rejected")

# ANTHRACITE_ARENA=0: libc, no reservation; 1: the arena.
run(arena_off env ANTHRACITE_ARENA=0)
expect(arena_off "opened=1 config_enabled=0 config_cap=0 config_prefault=1 enabled=0 reserved=0 prefaulted=0")
run(arena_on env ANTHRACITE_ARENA=1)
expect(arena_on "opened=1 config_enabled=1 .* enabled=1 reserved=[1-9]")
expect_not(arena_on "status=rejected")
foreach(value yes 00 " ")
  run(arena_bad env "ANTHRACITE_ARENA=${value}")
  expect(arena_bad "opened=1 config_enabled=1 .* enabled=1 reserved=[1-9]")
  expect_once(arena_bad "event=ingress kind=env.ANTHRACITE_ARENA status=rejected reason=malformed fallback=arena_on")
endforeach()
run(arena_empty env ANTHRACITE_ARENA=)
expect_once(arena_empty "event=ingress kind=env.ANTHRACITE_ARENA status=rejected reason=malformed fallback=arena_on")

# ANTHRACITE_ARENA_MAX: a count from the first commit (100 MiB) to 64 GiB is the reservation.
run(max_valid env ANTHRACITE_ARENA_MAX=209715200 ANTHRACITE_ARENA_NO_PREFAULT=1)
expect(max_valid "opened=1 config_enabled=1 config_cap=209715200 config_prefault=0 enabled=1 reserved=209715200 prefaulted=0")
expect_not(max_valid "status=rejected")
run(max_low env ANTHRACITE_ARENA_MAX=50000000)
expect(max_low "config_cap=0 .* enabled=1 reserved=[1-9]")
expect_once(max_low "event=ingress kind=env.ANTHRACITE_ARENA_MAX status=rejected reason=out_of_range fallback=arena_reserve_auto")
run(max_high env ANTHRACITE_ARENA_MAX=100000000000)
expect(max_high "config_cap=68719476736 .* reserved=68719476736 ")
expect_once(max_high "event=ingress kind=env.ANTHRACITE_ARENA_MAX status=rejected reason=out_of_range fallback=arena_reserve_limit")
foreach(entry 200M:malformed -5:malformed 99999999999999999999999:out_of_range)
  string(REPLACE ":" ";" parts "${entry}")
  list(GET parts 0 value)
  list(GET parts 1 reason)
  run(max_bad env "ANTHRACITE_ARENA_MAX=${value}")
  expect(max_bad "config_cap=0 .* enabled=1 reserved=[1-9]")
  expect_once(max_bad "event=ingress kind=env.ANTHRACITE_ARENA_MAX status=rejected reason=${reason} fallback=arena_reserve_auto")
endforeach()
run(max_empty env ANTHRACITE_ARENA_MAX=)
expect_once(max_empty "event=ingress kind=env.ANTHRACITE_ARENA_MAX status=rejected reason=malformed fallback=arena_reserve_auto")

# ANTHRACITE_ARENA_NO_PREFAULT is a switch: 0 keeps the prefault (before: any value turned it
# off), 1 turns it off, anything else is rejected and keeps it.
run(no_prefault_0 env ANTHRACITE_ARENA_NO_PREFAULT=0)
expect(no_prefault_0 "config_prefault=1 enabled=1 reserved=[1-9][0-9]* prefaulted=${PREFAULTS}")
expect_not(no_prefault_0 "status=rejected")
run(no_prefault_1 env ANTHRACITE_ARENA_NO_PREFAULT=1)
expect(no_prefault_1 "config_prefault=0 enabled=1 reserved=[1-9][0-9]* prefaulted=0")
run(no_prefault_bad env ANTHRACITE_ARENA_NO_PREFAULT=yes)
expect(no_prefault_bad "config_prefault=1 enabled=1 reserved=[1-9][0-9]* prefaulted=${PREFAULTS}")
expect_once(no_prefault_bad "event=ingress kind=env.ANTHRACITE_ARENA_NO_PREFAULT status=rejected reason=malformed fallback=arena_prefault_on")
