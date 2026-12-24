(* The runner of tests/os_win/verify_win_pure.py: what src/os_win decides without a call. argv[1] says which of its
   rules is asked, argv[2] is a file of cases, each four bytes that say how long it is (the lowest first) and so many
   bytes. For each case one line is told, texts as hexadecimal digits. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os_win/change_records.sats"
staload "os_win/desktop_link.sats"
staload "os/beside_names.sats"
staload "os_win/files_names.sats"
staload "os_win/files_path.sats"
staload "os_win/files_time.sats"
staload "os_win/lock_holder.sats"
staload "os_win/base/command_line.sats"
staload "os_win/base/machine_records.sats"
staload "os_win/base/numbers.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
#include "foundation/checked_ix.hats"

(* ---- Texts and numbers of a case ------------------------------------------------------ *)

fun digit_print(d: int): void = print_char(int2char0(if d < 10 then 48 + d else 87 + d))

fun byte_print(v: int): void = let
    val high = v / 16
    val () = digit_print(high)
in
    digit_print(v - 16 * high)
end

fun hex_from{i,n:nat | i <= n} .<n-i>. (b: !Buf, n: int(n), i: int(i)): void =
    if i < n then let
        val () = byte_print(buf_peek(b, i))
    in
        hex_from(b, n, i + 1)
    end

fun hex_print(b: !Buf): void = hex_from(b, buf_len(b), 0)

(* The byte at i, 0 where the case has none. *)
fun byte_at(b: !Buf, i: Nat): ByteValue = let
    val v = buf_peek(b, i)
in
    if v < 0 then 0 else v
end

fun byte_llint(b: !Buf, i: Nat): [v:nat | v <= 255] llint(v) = let
    val v = byte_at(b, i)
in
    llint_of_int(v)
end

(* The word of 32 bits at i. *)
fun word_print_at(b: !Buf, i: Nat): Word =
    byte_llint(b, i)
        + 256LL * byte_llint(b, i + 1)
        + 65536LL * byte_llint(b, i + 2)
        + 16777216LL * byte_llint(b, i + 3)

fun text_of(b: !Buf): Buf = need_path_of(b)

fun bool_print(b: bool): void = print_string(if b then " 1" else " 0")

(* ---- Paths and names --------------------------------------------------------------------- *)

fun path_case(b: !Buf): void = let
    val path = text_of(b)
    val sound = path_is_sound(path)
    val () = print_string(if sound then "1" else "0")
    val () = bool_print(name_is_sound(path))
    val () =
        if sound then let
            val () = bool_print(path_is_whole(path))
            val spelled = path_spelled(path)
            val () = print_string(" ")
            val () = hex_print(spelled)
            val whole = path_is_whole(path)
            val () =
                if whole then let
                    val free = path_without_limit(spelled)
                    val () = print_string(" ")
                    val () = hex_print(free)
                in
                    buf_free(free)
                end
        in
            buf_free(spelled)
        end
in
    buf_free(path)
end

fun name_case(b: !Buf): void = let
    val path = text_of(b)

    fun told(name: Buf): void = let
        val () = print_string(" ")
        val () = hex_print(name)
    in
        buf_free(name)
    end

    val () = print_string("name")
    val () = told(copy_name(buf_cstr(path)))
    val () = told(path_beside(buf_cstr(path), BesideNew(), 0))
    val () = told(path_beside(buf_cstr(path), BesideStaged(), 40))
    val () = told(path_beside(buf_cstr(path), BesideOld(), 7))
    val () = told(path_beside(buf_cstr(path), BesideOld(), 999))
in
    buf_free(path)
end

fun beside_case(b: !Buf): void = let
    val name = text_of(b)
    val () =
        case+ beside_read(name) of
        | ~BesideIsNot() => print_string("none")
        | ~BesideIs(use, kept) => let
                val () = (
                    case+ use of
                    | BesideNew() => print_string("new ")
                    | BesideStaged() => print_string("staged ")
                    | BesideOld() => print_string("old ")
                ): void
                val () = hex_print(kept)
            in
                buf_free(kept)
            end
in
    buf_free(name)
end

fun link_case(b: !Buf): void = let
    val url = text_of(b)
    val () =
        case+ link_kind(buf_cstr(url)) of
        | LinkOutside() => print_string("outside")
        | LinkRefused() => print_string("refused")
in
    buf_free(url)
end

(* ---- Times and counts ----------------------------------------------------------------------- *)

(* The two words of a time, and what becomes of it and of its way back. *)
fun time_case(b: !Buf): void = let
    val ticks = ticks_of_words(word_print_at(b, 4), word_print_at(b, 0))
    val seconds = tick_seconds(ticks)
    val part = tick_part(ticks)
    val back = ticks_at(seconds, part)
in
    print!(ticks, " ", seconds, " ", part, " ", back, " ", high_word(ticks), " ", low_word(ticks))
end

(* A signed number of 64 bits. *)
fun long_at(b: !Buf, i: Nat): AnyLong = let
    val low = word_print_at(b, i)
    val high = word_print_at(b, i + 4)
in
    if high < 2147483648LL then
        high * 4294967296LL + low
    else
        (high - 4294967296LL) * 4294967296LL + low
end

fun seconds_case(b: !Buf): void = let
    val part = int_word(int_of_llint_any(word_print_at(b, 8)))
in
    if part >= 0 then if part < 1000000000 then print!(ticks_at(long_at(b, 0), part))
end

and int_of_llint_any(v: Word): int = if v <= 2147483647LL then int_of_llint(v) else ~1

fun count_case(b: !Buf): void = print!(ticks_as_nanoseconds(long_at(b, 0), long_at(b, 8)))

(* ---- Rooms of bytes ---------------------------------------------------------------------------- *)

fun bytes_put{m:nat}{t:nat | t <= m}{i:nat | i <= t} .<t-i>. (
    bytes: &(@[byte][m]),
    b: !Buf,
    t: int(t),
    i: int(i)
): void =
    if i < t then let
        val v = byte_at(b, i)
        val () = bytes.[i] := byte_of_int(v)
    in
        bytes_put(bytes, b, t, i + 1)
    end

(* ---- Changes -------------------------------------------------------------------------------------- *)

fun kind_name(kind: ChangeKind): string =
    case+ kind of
    | ChangeCame() => "came"
    | ChangeWent() => "went"
    | ChangeWritten() => "written"
    | ChangeNamedAway() => "away"
    | ChangeNamedHere() => "here"

fun changes_print{n:nat} .<n>. (changes: !Told(n)): void =
    case+ changes of
    | ToldNil() => ()
    | ToldCons(path, kind, rest) => let
            val () = print!(" ", kind_name(kind), ":")
            val () = hex_print(path)
        in
            changes_print(rest)
        end

stadef CHANGE_ROOM = 65536

macdef CHANGE_ROOM = 65536

(* An array that is given its value where it is declared is written out cell by cell in the C. *)
typedef ChangeRoom = @[byte][65536]

fun change_case(b: !Buf): void = let
    var bytes: ChangeRoom?
    val () = array_initize_elt<byte>(bytes, i2sz(CHANGE_ROOM), byte_of_int(255))
    val size = buf_len(b)
    val t = (if size <= 65536 then size else 65536): natLte(CHANGE_ROOM)
    val () = bytes_put(bytes, b, t, 0)
    var telling: Telling = @{changes = ToldNil(), count = 0, whole = TellsAll()}
    val () = records_told(bytes, t, telling)
    val+ @{changes = changes, count = count, whole = whole} = telling
    val () = (
        case+ whole of
        | TellsAll() => print!("all ", count)
        | TellsSome() => print!("some ", count)
    ): void
    val () = changes_print(changes)
in
    told_free(changes)
end

(* ---- The command line ------------------------------------------------------------------------------- *)

fun line_bytes_print{o:nat | o <= LINE_BYTES} .<LINE_BYTES-o>. (line: &LineBytes, o: int(o)): void =
    if o < LINE_BYTES then let
        val c = byte_nat(line.[o])
    in
        if c <> 0 then let
            val () = byte_print(c)
        in
            line_bytes_print(line, o + 1)
        end
    end

fun words_print{k,n:nat | k <= n; n <= WORDS_MAX} .<n-k>. (
    line: &LineBytes,
    starts: &WordStarts,
    n: int(n),
    k: int(k)
): void =
    if k < n then let
        val start = starts.[k]
        val () = print!(" ", word_size(line, start), ":")
        val () = line_bytes_print(line, start)
        val () = word_as_path(line, start)
        val () = print_string("/")
        val () = line_bytes_print(line, start)
    in
        words_print(line, starts, n, k + 1)
    end

fun command_case(b: !Buf): void = let
    var line: LineBytes?
    val () = array_initize_elt<byte>(line, i2sz(LINE_BYTES), byte_of_int(255))
    var starts = @[natLt(LINE_BYTES)][WORDS_MAX] (0)
    val size = buf_len(b)
in
    if size < LINE_BYTES then let
        val () = bytes_put(line, b, size, 0)
        val n = command_words(line, size, starts)
        val () = print!(n)
    in
        words_print(line, starts, n, 0)
    end
end

(* ---- The processors ------------------------------------------------------------------------------------ *)

fun cores_print{t:nat | t <= MACHINE_BYTES}{o:nat | o <= t} .<t-o>. (
    bytes: &MachineBytes,
    t: int(t),
    o: int(o),
    group: ProcessorGroup
): void =
    if o < t then let
        val mask = core_mask(bytes, t, o, group)
        val () = if mask <> 0ULL then print!(" ", mask)
    in
        cores_print(bytes, t, record_behind(bytes, t, o), group)
    end

(* The case starts with the group that is asked about, two bytes; the mask of processor 0 is asked of the caches. *)
fun machine_case(b: !Buf): void = let
    var bytes: MachineBytes?
    val () = array_initize_elt<byte>(bytes, i2sz(MACHINE_BYTES), byte_of_int(0))
    val group = int_of_llint(byte_llint(b, 0) + 256LL * byte_llint(b, 1))
    val rest = buf_skip(b, 2)
    val size = buf_len(rest)
    val t = (if size <= 131072 then size else 131072): natLte(MACHINE_BYTES)
    val () = bytes_put(bytes, rest, t, 0)
    val () = buf_free(rest)
    val first = next_core(bytes, t, 0, group)
    val () = print!(first)
    val () = cores_print(bytes, t, 0, group)
    val two = cache_of(bytes, t, 2, group, 1ULL)
    val three = cache_of(bytes, t, 3, group, 1ULL)
in
    print!(
        " L2 ",
        two.mask,
        " ",
        two.bytes,
        " ",
        cores_behind(bytes, t, group, two.mask),
        " L3 ",
        three.mask,
        " ",
        three.bytes
    )
end

and buf_skip(b: !Buf, k: natLt(3)): Buf = let
    var rest: Buf = buf_make(buf_len(b) + 1)

    fun pushed{i,n:nat | i <= n} .<n-i>. (rest: &Buf >> _, b: !Buf, n: int(n), i: int(i)): void =
        if i < n then let
            val () = buf_push(rest, byte_at(b, i))
        in
            pushed(rest, b, n, i + 1)
        end

    val n = buf_len(b)
    val () = if k <= n then pushed(rest, b, n, k)
in
    rest
end

(* ---- The holder of the lock ------------------------------------------------------------------------------- *)

stadef PID_ROOM = 64

macdef PID_ROOM = 64

fun line_from_print{l:addr}{i:nat | i <= PID_LINE_BYTES} .<PID_LINE_BYTES-i>. (
    at: !array_v(byte, l, PID_LINE_BYTES) | line: ptr(l),
    i: int(i)
): void =
    if i < PID_LINE_BYTES then let
        val () = byte_print(byte_nat(line->[i]))
    in
        line_from_print(at | line, i + 1)
    end

fun pid_case(b: !Buf): void = let
    var text = @[byte][PID_ROOM] (byte_of_int(0))
    val size = buf_len(b)
    val t = (if size <= 64 then size else 64): natLte(PID_ROOM)
    val () = bytes_put(text, b, t, 0)
    val pid = pid_named(view@ text | addr@ text, t)
    val () = print!(pid, " ")
    var line = @[byte][PID_LINE_BYTES] (byte_of_int(0))
    val start = pid_line_put(view@ line | addr@ line, pid)
in
    line_from_print(view@ line | addr@ line, start)
end

(* ---- The cases ------------------------------------------------------------------------------------------------ *)

fun case_told(rule: string, b: !Buf): void = let
    val () =
        if cstr_same(rule, "path") then
            path_case(b)
        else if cstr_same(rule, "name") then
            name_case(b)
        else if cstr_same(rule, "beside") then
            beside_case(b)
        else if cstr_same(rule, "link") then
            link_case(b)
        else if cstr_same(rule, "time") then
            time_case(b)
        else if cstr_same(rule, "seconds") then
            seconds_case(b)
        else if cstr_same(rule, "count") then
            count_case(b)
        else if cstr_same(rule, "change") then
            change_case(b)
        else if cstr_same(rule, "command") then
            command_case(b)
        else if cstr_same(rule, "machine") then
            machine_case(b)
        else if cstr_same(rule, "pid") then
            pid_case(b)
        else
            print_string("no such rule")
in
    print_newline()
end

fun part_pushed{k:nat} .<k>. (part: &Buf >> _, all: !Buf, o: Nat, k: int(k)): void =
    if k > 0 then let
        val () = buf_push(part, byte_at(all, o))
    in
        part_pushed(part, all, o + 1, k - 1)
    end

fun cases_told{b:nat} .<b>. (rule: string, all: !Buf, o: Nat, left: int(b)): void =
    if left > 0 then
        if o < buf_len(all) then let
            val size = int_word(int_of_llint_any(word_print_at(all, o)))
            val size = (if size < 0 then 0 else size): Nat
            var part: Buf = buf_make(1)
            val () = part_pushed(part, all, o + 4, size)
            val () = case_told(rule, part)
            val () = buf_free(part)
        in
            cases_told(rule, all, o + 4 + size, left - 1)
        end

implement main0() =
    case+ text_file_read(argument_at(2)) of
    | ~TextFile(all) => let
            val () = cases_told(argument_at(1), all, 0, 1000000)
            val () = buf_free(all)
        in
            println!("event=win_pure_contracts live=", mem_live())
        end
    | ~TextFileError(_) => println!("event=win_pure_contracts status=failed reason=no_file")
