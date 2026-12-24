(* os/process.sats over what Windows tells of the running program. Its texts are UTF-16; each becomes UTF-8
   and stays in static storage, for nothing here may take memory (os/process.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/arith64_strict.hats"
#include "foundation/quotient.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "os/threads.sats"
staload "os_win/base/command_line.sats"
staload "os_win/base/numbers.sats"
staload "os_win/base/process_c.sats"
#include "foundation/checked_ix.hats"

(* The command line and the variables, in static storage; where each is, is told by a function, for patsopt looks through
   an address taken where it is used to what the block was declared as. *)
var command_block: CommandBlock?
var variable_block: VariableBlock?

fn command_room():<> [l:addr] ptr(l) = addr@ command_block

fn variable_room():<> [l:addr] ptr(l) = addr@ variable_block

(* ---- The command line ------------------------------------------------------------------- *)

(* The word of size bytes at start, its 0 with them, stays from the byte o on. *)
fn word_text{s,k,o:nat | s + k <= LINE_BYTES; o + k <= LINE_BYTES}(
    line: &LineBytes,
    start: int(s),
    size: int(k),
    kept: &LineBytes,
    o: int(o)
):<!ref> string = let
    val text = ptr_add<byte>(addr@ line, start)
    val to = ptr_add<byte>(addr@ kept, o)
in
    os_text_kept{..}{LINE_BYTES,LINE_BYTES,o,s,k}(view@ kept, view@ line | to, text, i2sz(size))
end

(* The words from k on, the first count of them there, from the byte o of what stays on: how many have a place. *)
fun words_kept{c:nat | c <= WORDS_MAX}{k:nat | k <= c}{o:nat | o <= LINE_BYTES} .<c-k>. (
    words: &Words,
    starts: &WordStarts,
    line: &LineBytes,
    kept: &LineBytes,
    count: int(c),
    k: int(k),
    o: int(o)
):<!ref,!wrt> natLte(WORDS_MAX) =
    if k >= count then
        k
    else let
        val start = starts.[k]
        val () = word_as_path(line, start)
        val size = word_size(line, start) + 1
    in
        if start + size > LINE_BYTES then
            k
        else if o + size > LINE_BYTES then
            k
        else let
            val word = word_text(line, start, size, kept, o)
            val () = words.[k] := stropt0_some(word)
        in
            words_kept(words, starts, line, kept, count, k + 1, o + size)
        end
    end

(* The bytes of the command line, now in the room, without the 0 behind them; 0 when it does not fit. *)
fn line_read(line: &LineBytes):<!ref> natLt(LINE_BYTES) = let
    val got = int_word(os_line_to_utf8(
        CP_UTF8,
        0u,
        os_command_line(),
        ~1,
        line,
        LINE_BYTES,
        the_null_ptr,
        the_null_ptr
    ))
in
    if got <= 0 then
        0
    else if got <= LINE_BYTES then
        got - 1
    else
        0
end

(* What os_command_once runs, once. *)
fun command_read{l:addr}(
    at: !CommandRoom(l) | once: OnceAt,
    room: ptr(l),
    context: OnceContext
): int(1) = let
    prval (head, words, starts, line, kept) = at
    val at_words = ptr_add<byte>(room, WORDS_AT)
    val at_starts = ptr_add<byte>(room, STARTS_AT)
    val at_line = ptr_add<byte>(room, LINE_AT)
    val at_kept = ptr_add<byte>(room, KEPT_LINE_AT)
    val size = line_read(!at_line)
    val count = command_words(!at_line, size, !at_starts)
    val () = room->count := words_kept(!at_words, !at_starts, !at_line, !at_kept, count, 0, 0)
    prval () = at := (head, words, starts, line, kept)
in
    1
end

implement argument_count() = let
    val room = command_room()
    (* always done: the reader answers 1 *)
    val (at, give_back | _) = os_command_once(room, command_read, room, the_null_ptr)
    prval (head, words, starts, line, kept) = at
    val count = room->count
    prval () = give_back((head, words, starts, line, kept))
in
    count
end

fn word_of(words: &Words, i: natLt(WORDS_MAX)):<> string = let
    val word = words.[i]
in
    if stropt_is_some(word) then
        stropt_unsome(word)
    else
        ""
end

implement argument_at(i) =
    if i < 0 then
        ""
    else if i < WORDS_MAX then let
        val room = command_room()
        (* always done: the reader answers 1 *)
        val (at, give_back | _) = os_command_once(room, command_read, room, the_null_ptr)
        prval (head, words, starts, line, kept) = at
        val at_words = ptr_add<byte>(room, WORDS_AT)
        val word = word_of(!at_words, i)
        prval () = give_back((head, words, starts, line, kept))
    in
        word
    end else
        ""

(* ---- The variables ----------------------------------------------------------------------- *)

(* The variables whose value is a path: Windows writes one with '\\', the program with '/'. *)
fn is_path_variable(name: string):<> bool =
    if cstr_same(name, "APPDATA") then
        true
    else if cstr_same(name, "LOCALAPPDATA") then
        true
    else if cstr_same(name, "USERPROFILE") then
        true
    else if cstr_same(name, "WINDIR") then
        true
    else if cstr_same(name, "TEMP") then
        true
    else if cstr_same(name, "TMP") then
        true
    else if cstr_same(name, "ANTHRACITE_CONFIG_DIR") then
        true
    else if cstr_same(name, "ANTHRACITE_TEXT_DATA") then
        true
    else if cstr_same(name, "ANTHRACITE_UNICODE_SOURCE") then
        true
    else if cstr_same(name, "ANTHRACITE_ARABIC_FONT") then
        true
    else if cstr_same(name, "ANTHRACITE_SYMBOL_FONT") then
        true
    else
        cstr_same(name, "ANTHRACITE_EMOJI_FONT")

macdef CHAR_SLASH = 47
macdef CHAR_BACKSLASH = 92

fun slashes_put{n:nat | n <= LINE_BYTES}{i:nat | i <= n} .<n-i>. (
    text: &LineBytes,
    n: int(n),
    i: int(i)
):<!ref> void =
    if i < n then let
        val () =
            if byte_nat(text.[i]) = CHAR_BACKSLASH then let
                (* what it answers is where it wrote *)
                val _ = os_byte_put{..}{LINE_BYTES,i}(
                    view@ text | ptr_add<byte>(addr@ text, i),
                    CHAR_SLASH,
                    i2sz(1)
                )
            in
            end
    in
        slashes_put(text, n, i + 1)
    end

(* What a question found: its value is the first size bytes of the text, the last of them a 0. *)
typedef ValueRead = [n:int | ~1 <= n; n <= LINE_BYTES] int(n)

macdef NO_VALUE = ~1

(* The units of the value as text; none for one that does not fit, or is longer than a variable can be. *)
fn value_text{u:nat | u < UNITS_MAX}(
    units: &Units,
    text: &LineBytes,
    u: int(u),
    path: string
):<!ref> ValueRead = let
    val got = int_word(os_units_to_utf8(
        CP_UTF8,
        0u,
        units,
        u + 1,
        text,
        LINE_BYTES,
        the_null_ptr,
        the_null_ptr
    ))
in
    if got <= 0 then
        NO_VALUE
    else if got > LINE_BYTES then
        NO_VALUE
    else let
        val () = if is_path_variable(path) then slashes_put(text, got, 0)
    in
        got
    end
end

(* The value of the variable now, in text; name_units and units are the rooms the question goes through. *)
fn value_now(
    name_units: &NameRoom,
    units: &Units,
    text: &LineBytes,
    name: string
):<!ref> ValueRead = let
    val named = int_word(os_name_to_units(CP_UTF8, 0u, name, ~1, name_units, NAME_UNITS))
in
    if named <= 0 then
        NO_VALUE
    else let
        val () = os_last_error_set(0u)
        val u = int_word(g0uint2int_uint_int(os_environment(name_units, units, i2u(UNITS_MAX))))
    in
        if u < 0 then
            NO_VALUE
        else if u >= UNITS_MAX then
            NO_VALUE
        else if u > 0 then
            value_text(units, text, u, name)
        else if os_last_error() = 0u then
            value_text(units, text, 0, name)
        else
            NO_VALUE
    end
end

(* Whether the n bytes of text, the last of them a 0, are the string value. *)
fun is_same_text{n:nat | n <= LINE_BYTES}{m,i:nat | i <= m; i <= n} .<n-i>. (
    text: &LineBytes,
    n: int(n),
    value: string(m),
    i: int(i)
):<> bool =
    if i >= n then
        false
    else let
        val c = byte_nat(text.[i])
    in
        if string_is_atend(value, i2sz(i)) then
            c = 0
        else if str_byte(value, i) = c then
            is_same_text(text, n, value, i + 1)
        else
            false
    end

(* The place of the variable among those kept, or count when it is none of them. *)
fun place_of{c:nat | c <= VARIABLES_MAX}{k:nat | k <= c} .<c-k>. (
    variables: &Variables,
    count: int(c),
    k: int(k),
    name: string
):<> [r:nat | r <= c] int(r) =
    if k >= count then
        k
    else let
        val kept = variables.[k].name
        val same = (
            if stropt_is_some(kept) then
                cstr_same(stropt_unsome(kept), name)
            else
                false
        ): bool
    in
        if same then
            k
        else
            place_of(variables, count, k + 1, name)
    end

(* The first n bytes of text, the last of them a 0, stay from the byte o on. *)
fn value_stays{n,o:nat | n <= LINE_BYTES; o + n <= VARIABLE_BYTES}(
    text: &LineBytes,
    n: int(n),
    kept: &KeptBytes,
    o: int(o)
):<!ref> string = let
    val to = ptr_add<byte>(addr@ kept, o)
in
    os_text_kept{..}{VARIABLE_BYTES,LINE_BYTES,o,0,n}(
        view@ kept, view@ text | to,
        addr@ text,
        i2sz(n)
    )
end

fn name_stays{k,o:nat | o + k + 1 <= VARIABLE_BYTES}(
    name: string(k),
    k: size_t(k),
    kept: &KeptBytes,
    o: int(o)
):<!ref> string = let
    val to = ptr_add<byte>(addr@ kept, o)
in
    os_string_kept{..}{VARIABLE_BYTES,o,k}(view@ kept | to, name, succ(k))
end

(* Variable k is name and has the value in text, n bytes with the 0, kept from the byte o on. *)
fn variable_kept{k:nat | k < VARIABLES_MAX}{n,o:nat | n <= LINE_BYTES; o + n <= VARIABLE_BYTES}(
    now: &VariablesKept,
    variables: &Variables,
    text: &LineBytes,
    kept: &KeptBytes,
    k: int(k),
    name: string,
    n: int(n),
    o: int(o),
    count: natLte(VARIABLES_MAX)
):<!ref> Stropt0 = let
    val value = value_stays(text, n, kept, o)
    var variable: Variable = @{name = stropt0_some(name), value = stropt0_some(value)}
    var next: VariablesKept = @{count = count, used = o + n}
    (* what it answers is where it wrote *)
    val _ = os_variable_put(variables.[k], variable, sizeof<Variable>)
    (* and so does this *)
    val _ = os_kept_put(now, next, sizeof<VariablesKept>)
in
    stropt0_some(value)
end

(* A value there is no place for is none: it holds what a run asks for many times over. *)
fn variable_renewed{k:nat | k < VARIABLES_MAX}(
    now: &VariablesKept,
    variables: &Variables,
    text: &LineBytes,
    kept: &KeptBytes,
    k: int(k),
    name: string,
    n: natLte(LINE_BYTES),
    count: natLte(VARIABLES_MAX)
):<!ref> Stropt0 = let
    val o = now.used
in
    if o + n <= VARIABLE_BYTES then
        variable_kept(now, variables, text, kept, k, name, n, o, count)
    else
        stropt_none()
end

(* The name as it stays: the caller's own string may not. *)
fn name_kept(now: &VariablesKept, kept: &KeptBytes, name: string):<!ref> Stropt0 = let
    val name = airlock_string(name)
    val size = string1_length(name)
    val o = now.used
in
    if size >= i2sz(NAME_UNITS) then
        stropt_none()
    else let
        val bytes = sz2i(size)
    in
        if o + bytes + 1 > VARIABLE_BYTES then
            stropt_none()
        else let
            val stays = name_stays(name, size, kept, o)
            var next: VariablesKept = @{count = now.count, used = o + bytes + 1}
            (* what it answers is where it wrote *)
            val _ = os_kept_put(now, next, sizeof<VariablesKept>)
        in
            stropt0_some(stays)
        end
    end
end

(* A variable asked for the first time. *)
fn variable_new(
    now: &VariablesKept,
    variables: &Variables,
    text: &LineBytes,
    kept: &KeptBytes,
    name: string,
    n: natLte(LINE_BYTES)
):<!ref> Stropt0 = let
    val count = now.count
in
    if count >= VARIABLES_MAX then
        stropt_none()
    else let
        val stays = name_kept(now, kept, name)
    in
        if stropt_is_some(stays) then
            variable_renewed(now, variables, text, kept, count, stropt_unsome(stays), n, count + 1)
        else
            stropt_none()
    end
end

(* One that was asked for before is told by the string it was told by then, unless its value is another now. *)
fn variable_again{k:nat | k < VARIABLES_MAX}(
    now: &VariablesKept,
    variables: &Variables,
    text: &LineBytes,
    kept: &KeptBytes,
    k: int(k),
    name: string,
    n: natLte(LINE_BYTES)
):<!ref> Stropt0 = let
    val named = variables.[k].name
    val value = variables.[k].value
    val same = (
        if stropt_is_some(value) then
            is_same_text(text, n, airlock_string(stropt_unsome(value)), 0)
        else
            false
    ): bool
in
    if same then
        value
    else if stropt_is_some(named) then
        variable_renewed(now, variables, text, kept, k, stropt_unsome(named), n, now.count)
    else
        stropt_none()
end

fn variable_told(
    now: &VariablesKept,
    variables: &Variables,
    text: &LineBytes,
    kept: &KeptBytes,
    name: string,
    n: ValueRead
):<!ref> Stropt0 =
    if n < 0 then
        stropt_none()
    else let
        val count = now.count
        val k = place_of(variables, count, 0, name)
    in
        if k < count then
            variable_again(now, variables, text, kept, k, name, n)
        else
            variable_new(now, variables, text, kept, name, n)
    end

implement environment_value(name) = let
    val room = variable_room()
    val (at | ()) = os_variables_take(room)
    prval (head, variables, name_units, units, text, kept) = at
    val at_variables = ptr_add<byte>(room, VARIABLES_AT)
    val at_name = ptr_add<byte>(room, NAME_AT)
    val at_units = ptr_add<byte>(room, UNITS_AT)
    val at_text = ptr_add<byte>(room, TEXT_AT)
    val at_kept = ptr_add<byte>(room, KEPT_AT)
    val n = value_now(!at_name, !at_units, !at_text, name)
    val told = variable_told(room->now, !at_variables, !at_text, !at_kept, name, n)
    val () = os_variables_give((head, variables, name_units, units, text, kept) | room)
in
    told
end

(* ---- The clock and the memory --------------------------------------------------------------- *)

implement mono_ns() = monotonic_time()

implement pause_microseconds(us) = thread_pause(us)

(* The memory that is in the machine for the process, in KiB; held at the greatest int, 2 TiB of it. *)
fn kibibytes_of{n:nat | n <= WHOLE_MAX}(bytes: llint(n)):<> [r:nat | r <= I32_MAX] int(r) = let
    prval () = quotient_le{n,1024}()
    val kib = bytes / 1024LL
in
    if kib <= 2147483647LL then
        int_of_llint(kib)
    else
        2147483647
end

implement resident_kb() = let
    var counters: MemoryCounters?
    val size = g0uint2uint_size_uint(sizeof<MemoryCounters>)
in
    if os_memory_counters(os_this_process(), counters, size) != 0 then let
        prval () = opt_unsome(counters)
        val kib = kibibytes_of(whole_number(counters.WorkingSetSize))
        prval () = topize(counters)
    in
        kib
    end else let
        prval () = opt_unnone(counters)
    in
        0
    end
end
