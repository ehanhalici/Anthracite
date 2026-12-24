%{#
#include <string.h>
#include <windows.h>
#include <psapi.h>
%}

(* What the runtime kernel's part of the backend asks of Windows, as it answers: the *_win.dats of this
   directory read each answer once and nobody else imports this face. What a call writes is its own room and
   nothing else, so a question that makes it is still one (os/process.sats asks with :<!ref>). *)
staload "foundation/arith.sats"
staload "foundation/doc_pixel.sats"
staload "os_win/handle.sats"
staload "os_win/base/command_line.sats"

(* A long long, whatever it holds. *)
typedef AnyLong = [v:int | I64_MIN <= v; v <= I64_MAX] llint(v)

(* ---- Text ---- *)

(* The units of the command line of the process, a 0 behind them; they stay for the whole run. *)
fun os_command_line():<!ref> ptr = "mac#GetCommandLineW"

macdef CP_UTF8 = $extval(uint, "CP_UTF8")

(* The longest value of a variable, and the longest path, in units with the 0 behind them. *)
stadef UNITS_MAX = 32768

macdef UNITS_MAX = 32768

typedef Units = @[usint][UNITS_MAX]

(* The units up to a 0, that one with them (count ~1), as UTF-8 into the n bytes of text: how many bytes were
   written, the 0 with them; 0 when they do not fit. Half a pair of surrogates becomes U+FFFD. flags is 0, and the
   two last are the_null_ptr. *)
fun os_line_to_utf8{n:nat}(
    page: uint,
    flags: uint,
    units: ptr,
    count: int(~1),
    text: &(@[byte][n]) >> _,
    room: int(n),
    default_char: ptr,
    used_default: ptr
):<!ref> int = "mac#WideCharToMultiByte"
(* The same of units in a room, count of them. *)
fun os_units_to_utf8{n,k:nat | k <= UNITS_MAX}(
    page: uint,
    flags: uint,
    units: &Units,
    count: int(k),
    text: &(@[byte][n]) >> _,
    room: int(n),
    default_char: ptr,
    used_default: ptr
):<!ref> int = "mac#WideCharToMultiByte"
(* The C string text (count ~1) as units into the n units of units, its 0 with them: how many there are; 0
   when they do not fit. *)
fun os_name_to_units{n:nat}(
    page: uint,
    flags: uint,
    text: string,
    count: int(~1),
    units: &(@[usint][n]) >> _,
    room: int(n)
):<!ref> int = "mac#MultiByteToWideChar"

(* The names of variables the program asks for are short. *)
stadef NAME_UNITS = 256

macdef NAME_UNITS = 256

typedef NameRoom = @[usint][NAME_UNITS]

(* The value of the variable: how many units it has without the 0 behind it, and with it when there are more
   than room; 0 for an empty value and for none, which the error of the thread tells apart when it was 0
   before. *)
fun os_last_error():<!ref> uint = "mac#GetLastError"
fun os_last_error_set(error: uint):<!ref> void = "mac#SetLastError"
fun os_environment(
    name: &NameRoom,
    value: &Units >> _,
    room: uint
):<!ref> uint = "mac#GetEnvironmentVariableW"

(* ---- Text that stays ---- *)

(* Copies count bytes, the last of them a 0, from the one numbered b of those at s into the room at l from the
   byte o on, and answers where they are now: a string for the whole run, for nothing in the room is written
   twice. *)
fun os_text_kept{l,s:addr}{n,m,o,b,k:nat | o + k <= n; b + k <= m}(
    room: !array_v(byte, l, n), from: !array_v(byte, s, m) | to: ptr(l + o * sizeof(byte)),
    text: ptr(s + b * sizeof(byte)),
    count: size_t(k)
):<!ref> string = "mac#memcpy"
(* The same of a C string of count - 1 bytes. *)
fun os_string_kept{l:addr}{n,o,k:nat | o + k + 1 <= n}(
    room: !array_v(byte, l, n) | to: ptr(l + o * sizeof(byte)),
    text: string(k),
    count: size_t(k + 1)
):<!ref> string = "mac#memcpy"

(* A room in static storage is one block of words that starts as zeros (Block), and its parts lie one behind the other
   in it, each from the byte on that is said here: a record of ATS has no arrays in it. *)

(* The command line. Zeros is one that was not read yet. *)
typedef CommandHead = @{
    once = ptr,
    count = natLte(WORDS_MAX)
}

typedef Words = @[Stropt0][WORDS_MAX]

stadef WORDS_AT = 16
stadef STARTS_AT = 520
stadef LINE_AT = 772
stadef KEPT_LINE_AT = 131844

macdef WORDS_AT = 16
macdef STARTS_AT = 520
macdef LINE_AT = 772
macdef KEPT_LINE_AT = 131844

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef CommandBlock = @[ullint][32865]

(* Its head, the words as they stay, where they are in the line, the line as it is read, and the text that stays. *)
viewdef CommandRoom(l:addr) =
    @(
        CommandHead @ l,
        Words @ (l + WORDS_AT * sizeof(byte)),
        WordStarts @ (l + STARTS_AT * sizeof(byte)),
        LineBytes @ (l + LINE_AT * sizeof(byte)),
        LineBytes @ (l + KEPT_LINE_AT * sizeof(byte))
    )

(* What fills it: 1 when that is done. *)
typedef OnceAt = $extype "PINIT_ONCE"
typedef OnceContext = $extype "PVOID *"
typedef CommandReader = {l:addr}(!CommandRoom(l) | OnceAt, ptr(l), OnceContext) -<fun1> int(1)

(* The first to ask has read run, with the room as its word; whoever asks meanwhile waits. The room is not written
   after that, and is lent to be read. context is the_null_ptr. *)
fun os_command_once{l:addr}(
    once: ptr(l),
    read: CommandReader,
    room: ptr(l),
    context: ptr
):<!ref>(CommandRoom(l), CommandRoom(l) -<lin,prf> void | int) = "mac#InitOnceExecuteOnce"

(* The most variables asked for, and the bytes their names and values take. *)
stadef VARIABLES_MAX = 128
stadef VARIABLE_BYTES = 262144

macdef VARIABLES_MAX = 128
macdef VARIABLE_BYTES = 262144

(* A variable that was asked for and what it was told to be. *)
typedef Variable = @{
    name = Stropt0,
    value = Stropt0
}

(* How many variables are kept, and how many bytes of what stays are taken. *)
typedef VariablesKept = @{
    count = natLte(VARIABLES_MAX),
    used = natLte(VARIABLE_BYTES)
}

typedef VariablesHead = @{
    lock = ptr,
    now = VariablesKept
}

typedef Variables = @[Variable][VARIABLES_MAX]
typedef KeptBytes = @[byte][VARIABLE_BYTES]

stadef VARIABLES_AT = 16
stadef NAME_AT = 2064
stadef UNITS_AT = 2576
stadef TEXT_AT = 68112
stadef KEPT_AT = 199184

macdef VARIABLES_AT = 16
macdef NAME_AT = 2064
macdef UNITS_AT = 2576
macdef TEXT_AT = 68112
macdef KEPT_AT = 199184

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef VariableBlock = @[ullint][57666]

(* Its head, the variables that were asked for, the rooms a question goes through (the name, the value in units and
   as text), and the texts that stay. *)
viewdef VariableRoom(l:addr) =
    @(
        VariablesHead @ l,
        Variables @ (l + VARIABLES_AT * sizeof(byte)),
        NameRoom @ (l + NAME_AT * sizeof(byte)),
        Units @ (l + UNITS_AT * sizeof(byte)),
        LineBytes @ (l + TEXT_AT * sizeof(byte)),
        KeptBytes @ (l + KEPT_AT * sizeof(byte))
    )

(* An open lock is zeros; what is in the room is had from the lock alone. *)
fun os_variables_take{l:addr}(
    room: ptr(l)
):<!ref>(VariableRoom(l) | void) = "mac#AcquireSRWLockExclusive"
fun os_variables_give{l:addr}(
    lent: VariableRoom(l) | room: ptr(l)
):<!ref> void = "mac#ReleaseSRWLockExclusive"

(* What the process remembers of a question is no part of its answer, so these three write what os/process.sats may ask
   with :<!ref>: a variable, how many there are, and one byte of the text, count 1. *)
fun os_variable_put(
    cell: &Variable >> _,
    now: &Variable,
    size: size_t(sizeof(Variable))
):<!ref> ptr = "mac#memcpy"
fun os_kept_put(
    cell: &VariablesKept >> _,
    now: &VariablesKept,
    size: size_t(sizeof(VariablesKept))
):<!ref> ptr = "mac#memcpy"
fun os_byte_put{l:addr}{n,i:nat | i < n}(
    text: !array_v(byte, l, n) | at: ptr(l + i * sizeof(byte)),
    value: natLt(256),
    count: size_t(1)
):<!ref> ptr = "mac#memset"

(* ---- The process ---- *)

fun os_this_process():<> ptr = "mac#GetCurrentProcess"

typedef MemoryCounters = $extype_struct "PROCESS_MEMORY_COUNTERS" of {
    cb = uint,
    WorkingSetSize = ullint
}

(* Every int from here on is 0 when the call failed; what it writes is there when it did not, and only then. *)
fun os_memory_counters(
    process: ptr,
    counters: &MemoryCounters? >> opt(MemoryCounters, r != 0),
    size: uint
):<!ref> #[r:int] int(r) = "mac#K32GetProcessMemoryInfo"

(* ---- Clocks and waiting ---- *)

(* Both always answer on every system the program runs on. *)
fun os_counter(count: &AnyLong >> _):<!ref> int = "mac#QueryPerformanceCounter"
fun os_counter_rate(rate: &AnyLong >> _):<!ref> int = "mac#QueryPerformanceFrequency"

macdef CREATE_WAITABLE_TIMER_HIGH_RESOLUTION =
    $extval(uint, "CREATE_WAITABLE_TIMER_HIGH_RESOLUTION")
macdef TIMER_MODIFY_STATE = $extval(uint, "TIMER_MODIFY_STATE")
macdef SYNCHRONIZE = $extval(uint, "SYNCHRONIZE")

(* A timer of this thread's own; null when there is none. attributes and name are the_null_ptr. *)
fun os_timer_new(
    attributes: ptr,
    name: ptr,
    flags: uint,
    access: uint
):<!wrt> [l:agez] (option_v(Held(l), l > null) | ptr(l)) = "mac#CreateWaitableTimerExW"
(* Sets it off once, after -due ticks of 100 ns; period 0, the two others the_null_ptr, resume 0. *)
fun os_timer_set{l:addr}(
    held: !Held(l) | timer: ptr(l),
    due: &AnyLong,
    period: int,
    routine: ptr,
    argument: ptr,
    resume: int
):<!wrt> int = "mac#SetWaitableTimer"

macdef INFINITE = $extval(uint, "INFINITE")
macdef WAIT_OBJECT_0 = $extval(uint, "WAIT_OBJECT_0")

fun os_wait_one{l:addr}(
    held: !Held(l) | handle: ptr(l),
    milliseconds: uint
):<!wrt> uint = "mac#WaitForSingleObject"
fun os_close{l:addr}(held: Held(l) | handle: ptr(l)):<!wrt> int = "mac#CloseHandle"
fun os_sleep(milliseconds: uint):<!wrt> void = "mac#Sleep"

(* ---- Threads ---- *)

(* The stack is so large when it is needed; until then it takes addresses alone. *)
macdef STACK_SIZE_PARAM_IS_A_RESERVATION = $extval(uint, "STACK_SIZE_PARAM_IS_A_RESERVATION")

(* The word a body answers becomes the thread's end: the low half of it, in the register Windows looks in. Null when
   there is no thread; its number is written when there is one. *)
fun os_thread_new(
    attributes: ptr,
    stack: size_t,
    body: (ptr) -<fun1> ptr,
    word: ptr,
    flags: uint,
    number: &uint? >> opt(uint, l > null)
):<!wrt> #[l:agez] (option_v(Held(l), l > null) | ptr(l)) = "mac#CreateThread"
(* 1 when another thread had the processor. *)
fun os_yield():<!wrt> int = "mac#SwitchToThread"

macdef THREAD_QUERY_LIMITED_INFORMATION = $extval(uint, "THREAD_QUERY_LIMITED_INFORMATION")

(* A thread by its number, for as long as the handle is open. *)
fun os_thread_open(
    access: uint,
    inherit: int,
    number: uint
):<!ref> [l:agez] (option_v(Held(l), l > null) | ptr(l)) = "mac#OpenThread"
fun os_thread_close{l:addr}(held: Held(l) | handle: ptr(l)):<!ref> int = "mac#CloseHandle"

typedef ThreadTime = $extype_struct "struct _FILETIME" of {
    dwLowDateTime = uint,
    dwHighDateTime = uint
}

(* Ticks of 100 ns: when it was made and ended, and what it used in the system and outside it. *)
fun os_thread_times{l:addr}(
    held: !Held(l) | thread: ptr(l),
    made: &ThreadTime? >> opt(ThreadTime, r != 0),
    ended: &ThreadTime? >> opt(ThreadTime, r != 0),
    inside: &ThreadTime? >> opt(ThreadTime, r != 0),
    outside: &ThreadTime? >> opt(ThreadTime, r != 0)
):<!ref> #[r:int] int(r) = "mac#GetThreadTimes"

(* ---- Memory ---- *)

macdef MEM_RESERVE = $extval(uint, "MEM_RESERVE")
macdef MEM_COMMIT = $extval(uint, "MEM_COMMIT")
macdef MEM_RELEASE = $extval(uint, "MEM_RELEASE")
macdef PAGE_NOACCESS = $extval(uint, "PAGE_NOACCESS")
macdef PAGE_READWRITE = $extval(uint, "PAGE_READWRITE")

(* the_null_ptr when it is refused. *)
fun os_virtual_alloc(
    start: ptr,
    bytes: llint,
    how: uint,
    allowed: uint
):<!wrt> ptr = "mac#VirtualAlloc"
(* A whole range: bytes is 0. *)
fun os_virtual_free(start: ptr, bytes: llint, how: uint):<!wrt> int = "mac#VirtualFree"

(* The memory of the machine in pages, and the bytes of one. *)
typedef MachineMemory = $extype_struct "struct _PERFORMANCE_INFORMATION" of {
    PhysicalTotal = ullint,
    PageSize = ullint
}

fun os_machine_memory(
    memory: &MachineMemory? >> opt(MachineMemory, r != 0),
    size: uint
):<!ref> #[r:int] int(r) = "mac#K32GetPerformanceInfo"
