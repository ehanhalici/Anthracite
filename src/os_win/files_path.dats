#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os/files.sats"
staload "os_win/files_path.sats"

macdef CHAR_SPACE = 32
macdef CHAR_DOT = 46
macdef CHAR_SLASH = 47
macdef CHAR_COLON = 58
macdef CHAR_BACKSLASH = 92

(* ---- One name -------------------------------------------------------------------------- *)

(* The bytes from .. to of a buffer that has them. *)
typedef Start(n:int) = [f:nat | f <= n] int(f)

(* Bytes no name on Windows has: those below ' ', and " * / : < > ? \ | *)
fn is_plain(c: ByteValue):<> bool =
    if c < CHAR_SPACE then
        false
    else
        case+ c of
        | 34 => false
        | 42 => false
        | 47 => false
        | 58 => false
        | 60 => false
        | 62 => false
        | 63 => false
        | 92 => false
        | 124 => false
        | _ => true

fun is_plain_range{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    b: !BufN(n),
    i: int(i),
    t: int(t)
):<> bool =
    if i >= t then
        true
    else if is_plain(bufn_get(b, i)) then
        is_plain_range(b, i + 1, t)
    else
        false

(* Where the first '.' in the range is, or its end. *)
fun stem_end{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    b: !BufN(n),
    i: int(i),
    t: int(t)
):<> [r:nat | i <= r; r <= t] int(r) =
    if i >= t then
        i
    else if bufn_get(b, i) = CHAR_DOT then
        i
    else
        stem_end(b, i + 1, t)

(* The end of the range without the spaces there: Windows leaves them out before it looks for a device. *)
fun spaces_cut{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n} .<t-f>. (
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> [r:nat | f <= r; r <= t] int(r) =
    if t <= f then
        t
    else if bufn_get(b, t - 1) = CHAR_SPACE then
        spaces_cut(b, f, t - 1)
    else
        t

fn upper(c: ByteValue):<> ByteValue =
    if c < 97 then
        c
    else if c > 122 then
        c
    else
        c - 32

(* Whether the letters of word, all capitals, stand at f, in either case; there are three of them. *)
fn is_word3{n:nat | n <= SZ_MAX}{f:nat | f + 3 <= n}(
    b: !BufN(n),
    f: int(f),
    word: string(3)
):<> bool =
    if upper(bufn_get(b, f)) <> byte_nat(byte_of_int(char2u2int0(word[0]))) then
        false
    else if upper(bufn_get(b, f + 1)) <> byte_nat(byte_of_int(char2u2int0(word[1]))) then
        false
    else
        upper(bufn_get(b, f + 2)) = byte_nat(byte_of_int(char2u2int0(word[2])))

fn is_device3{n:nat | n <= SZ_MAX}{f:nat | f + 3 <= n}(b: !BufN(n), f: int(f)):<> bool =
    if is_word3(b, f, "CON") then
        true
    else if is_word3(b, f, "PRN") then
        true
    else if is_word3(b, f, "AUX") then
        true
    else
        is_word3(b, f, "NUL")

fn is_port{n:nat | n <= SZ_MAX}{f:nat | f + 3 <= n}(b: !BufN(n), f: int(f)):<> bool =
    if is_word3(b, f, "COM") then
        true
    else
        is_word3(b, f, "LPT")

(* The digits that number a port: 1 to 9, and the raised 1, 2 and 3 (U+00B9, U+00B2, U+00B3). *)
fn is_port_digit(c: ByteValue):<> bool = if c < 49 then false else c <= 57

fn is_raised_digit(first: ByteValue, second: ByteValue):<> bool =
    if first <> 194 then
        false
    else if second = 185 then
        true
    else if second = 178 then
        true
    else
        second = 179

(* "IN$" and "OUT$" after a CON at f. *)
fn is_console{n:nat | n <= SZ_MAX}{f,t:nat | f + 6 <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> bool =
    if not(is_word3(b, f, "CON")) then
        false
    else if t - f = 6 then
        is_word3(b, f + 3, "IN$")
    else if t - f = 7 then (
        if is_word3(b, f + 3, "OUT") then
            bufn_get(b, t - 1) = 36
        else
            false
    ) else
        false

fn is_device{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> bool = let
    val t = spaces_cut(b, f, stem_end(b, f, t))
    val n = t - f
in
    if n < 3 then
        false
    else if n = 3 then
        is_device3(b, f)
    else if n = 4 then (
        if is_port(b, f) then
            is_port_digit(bufn_get(b, f + 3))
        else
            false
    ) else if n = 5 then (
        if is_port(b, f) then
            is_raised_digit(bufn_get(b, f + 3), bufn_get(b, f + 4))
        else
            false
    ) else
        is_console(b, f, t)
end

macdef NAME_BYTES_MAX = 255

fn is_name{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> bool =
    if t <= f then
        false
    else if t - f > NAME_BYTES_MAX then
        false
    else if not(is_plain_range(b, f, t)) then
        false
    else let
        val last = bufn_get(b, t - 1)
    in
        if last = CHAR_SPACE then
            false
        else if last = CHAR_DOT then
            false
        else
            not(is_device(b, f, t))
    end

implement name_is_sound(name) = let
    val () = buf_index_borrow(name)
    val sound = is_name(name, 0, bufn_len(name))
    val () = buf_unindex_borrow(name)
in
    sound
end

(* ---- A path ----------------------------------------------------------------------------- *)

(* "." and ".." *)
fn is_dots{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> bool =
    if t - f = 1 then
        bufn_get(b, f) = CHAR_DOT
    else if t - f = 2 then (
        if bufn_get(b, f) = CHAR_DOT then
            bufn_get(b, f + 1) = CHAR_DOT
        else
            false
    ) else
        false

(* Where the next '/' from i on is, or the end. *)
fun part_end{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    b: !BufN(n),
    i: int(i),
    t: int(t)
):<> [r:nat | i <= r; r <= t] int(r) =
    if i >= t then
        i
    else if bufn_get(b, i) = CHAR_SLASH then
        i
    else
        part_end(b, i + 1, t)

(* The parts from i on; two '/' in a row are one, as everywhere. *)
fun parts_are_sound{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    b: !BufN(n),
    i: int(i),
    t: int(t)
):<> bool =
    if i >= t then
        true
    else if bufn_get(b, i) = CHAR_SLASH then
        parts_are_sound(b, i + 1, t)
    else let
        val e = part_end(b, i, t)
        val sound = (
            if is_dots(b, i, e) then
                true
            else
                is_name(b, i, e)
        ): bool
    in
        if not(sound) then
            false
        else if e <= i then
            (* never: the byte at i is no '/' *)
            false
        else
            parts_are_sound(b, e, t)
    end

(* How a path starts. *)
datatype PathStart =
    (* X:/ and X: alone *)
    | StartsAtDrive
    | StartsAtServer
    (* from the working directory, or from the root of its drive *)
    | StartsHere

fn is_letter(c: ByteValue):<> bool = let
    val c = upper(c)
in
    if c < 65 then false else c <= 90
end

fn has_drive{n:nat | n <= SZ_MAX}{t:nat | t <= n}(b: !BufN(n), t: int(t)):<> bool =
    if t < 2 then
        false
    else if bufn_get(b, 1) = CHAR_COLON then
        is_letter(bufn_get(b, 0))
    else
        false

fn path_start{n:nat | n <= SZ_MAX}{t:nat | t <= n}(b: !BufN(n), t: int(t)):<> PathStart =
    if has_drive(b, t) then
        StartsAtDrive()
    else if t < 2 then
        StartsHere()
    else if bufn_get(b, 0) <> CHAR_SLASH then
        StartsHere()
    else if bufn_get(b, 1) = CHAR_SLASH then
        StartsAtServer()
    else
        StartsHere()

(* "X:note" would mean the working directory that drive X once had. *)
fn is_drive_path{n:nat | n <= SZ_MAX}{t:nat | t <= n}(b: !BufN(n), t: int(t)):<> bool =
    if t <= 2 then
        t = 2
    else if bufn_get(b, 2) = CHAR_SLASH then
        parts_are_sound(b, 2, t)
    else
        false

(* The shares every server has that hold no files. *)
fn is_no_share{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> bool =
    if t - f = 4 then (
        if is_word3(b, f, "PIP") then
            upper(bufn_get(b, t - 1)) = 69
        else
            false
    ) else if t - f = 8 then (
        if not(is_word3(b, f, "MAI")) then
            false
        else if is_word3(b, f + 3, "LSL") then
            upper(bufn_get(b, t - 2)) = 79 andalso upper(bufn_get(b, t - 1)) = 84
        else
            false
    ) else
        false

(* "//./" and "//?/" are the devices: a server has a name, and so has its share. *)
fn is_server_path{n:nat | n <= SZ_MAX}{t:nat | t <= n}(b: !BufN(n), t: int(t)):<> bool =
    if t < 3 then
        false
    else let
        val server = part_end(b, 2, t)
    in
        if server >= t then
            false
        else if not(is_name(b, 2, server)) then
            false
        else let
            val share = part_end(b, server + 1, t)
        in
            if not(is_name(b, server + 1, share)) then
                false
            else if is_no_share(b, server + 1, share) then
                false
            else
                parts_are_sound(b, share, t)
        end
    end

fn is_path{n:nat | n <= SZ_MAX}{t:nat | t <= n}(b: !BufN(n), t: int(t)):<> bool =
    if t = 0 then
        false
    else
        case+ path_start(b, t) of
        | StartsAtDrive() => is_drive_path(b, t)
        | StartsAtServer() => is_server_path(b, t)
        | StartsHere() => parts_are_sound(b, 0, t)

implement path_is_sound(path) = let
    val () = buf_index_borrow(path)
    val sound = is_path(path, bufn_len(path))
    val () = buf_unindex_borrow(path)
in
    sound
end

implement path_is_whole(path) = let
    val () = buf_index_borrow(path)
    val start = path_start(path, bufn_len(path))
    val () = buf_unindex_borrow(path)
in
    case+ start of
    | StartsAtDrive() => true
    | StartsAtServer() => true
    | StartsHere() => false
end

(* ---- The two spellings -------------------------------------------------------------------- *)

(* Every byte c of the first t from i on becomes a d. *)
fun byte_replaced{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    b: !BufN(n),
    i: int(i),
    t: int(t),
    c: ByteValue,
    d: ByteValue
):<!wrt> void =
    if i < t then let
        val () = if bufn_get(b, i) = c then bufn_set(b, i, d)
    in
        byte_replaced(b, i + 1, t, c, d)
    end

fn respelled(b: !Buf, c: ByteValue, d: ByteValue):<!wrt> void = let
    val () = buf_index_borrow(b)
    val () = byte_replaced(b, 0, bufn_len(b), c, d)
in
    buf_unindex_borrow(b)
end

implement path_from_system(path) = respelled(path, CHAR_BACKSLASH, CHAR_SLASH)

implement path_spelled(path) = let
    var spelled: Buf = buf_clone(path, 0)
    val () = respelled(spelled, CHAR_SLASH, CHAR_BACKSLASH)
    val () =
        if buf_len(spelled) = 2 then
            if buf_byte_is(spelled, 1, CHAR_COLON) then buf_push(spelled, CHAR_BACKSLASH)
in
    spelled
end

(* ---- Long paths --------------------------------------------------------------------------- *)

fn appended_from{n,f:nat}(made: &Buf >> _, full: !BufN(n), f: int(f)):<1> void = let
    val size = bufn_len(full)
in
    if f <= size then
        buf_append_range(made, full, f, size - f)
    else
        ()
end

(* The bytes of full from f on behind the C string start. *)
fn behind{f:nat}(start: string, full: !Buf, f: int(f)):<1> Buf = let
    var made: Buf = buf_make(cstr_len(start))
    val () = buf_push_cstr(made, start)
    val () = buf_index_borrow(full)
    val () = appended_from(made, full, f)
    val () = buf_unindex_borrow(full)
in
    made
end

implement path_without_limit(full) =
    if buf_has_str_at(full, 0, "\\\\?\\") then
        buf_clone(full, 0)
    else if buf_has_str_at(full, 0, "\\\\.\\") then
        buf_clone(full, 0)
    else if buf_has_str_at(full, 0, "\\\\") then
        behind("\\\\?\\UNC\\", full, 2)
    else
        behind("\\\\?\\", full, 0)
