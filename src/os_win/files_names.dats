#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_win/files_names.sats"

macdef CHAR_SPACE = 32
macdef CHAR_MINUS = 45
macdef CHAR_DOT = 46
macdef CHAR_SLASH = 47
macdef CHAR_UNDERLINE = 95

(* ---- The hash --------------------------------------------------------------------------- *)

macdef FNV_START = 14695981039346656037ULL
macdef FNV_PRIME = 1099511628211ULL

fun hash_from{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    b: !BufN(n),
    i: int(i),
    t: int(t),
    h: ullint
):<> ullint =
    if i >= t then
        h
    else let
        val byte = g0int2uint_int_ullint(bufn_get(b, i))
    in
        hash_from(b, i + 1, t, g0uint_mul_ullint(g0uint_lxor_ullint(h, byte), FNV_PRIME))
    end

fn hash_of{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> ullint = hash_from(b, f, t, FNV_START)

fn hex_digit(d: natLt(16)):<> ByteValue = if d < 10 then 48 + d else 87 + d

(* The number from d on that v, one of 0 .. 15, is. *)
fun digit_from{d:nat | d < 16} .<16-d>. (v: ullint, d: int(d)):<> natLt(16) =
    if d + 1 >= 16 then
        d
    else if v = g0int2uint_int_ullint(d) then
        d
    else
        digit_from(v, d + 1)

(* The last left hexadecimal digits of h, the highest first. *)
fun push_hex{k:nat | k <= 16} .<k>. (b: &Buf >> _, h: ullint, left: int(k)):<1> void =
    if left > 0 then let
        val four = g0uint_land_ullint(g0uint_lsr_ullint(h, 4 * (left - 1)), 15ULL)
        val () = buf_push(b, hex_digit(digit_from(four, 0)))
    in
        push_hex(b, h, left - 1)
    end

macdef HASH_DIGITS = 16

(* ---- The last part of a path --------------------------------------------------------------- *)

fun name_start{n:nat | n <= SZ_MAX}{t:nat | t <= n} .<t>. (
    b: !BufN(n),
    t: int(t)
):<> [r:nat | r <= t] int(r) =
    if t = 0 then
        0
    else if bufn_get(b, t - 1) = CHAR_SLASH then
        t
    else
        name_start(b, t - 1)

(* Whether the bytes from f to t are the name of no file: none at all, "." or "..". *)
fn names_nothing{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> bool =
    if t - f = 0 then
        true
    else if bufn_get(b, t - 1) <> CHAR_DOT then
        false
    else if t - f = 1 then
        true
    else if t - f = 2 then
        bufn_get(b, f) = CHAR_DOT
    else
        false

(* ---- Beside a file --------------------------------------------------------------------------- *)

fn start_word(use: BesideFor):<> string =
    case+ use of
    | BesideNew() => ".anthracite-new-"
    | BesideOld() => ".anthracite-old-"

fn push_number(made: &Buf >> _, number: BesideNumber):<1> void =
    if number > 0 then let
        val () = buf_push(made, CHAR_MINUS)
        val () = buf_push(made, 48 + number / 100)
        val () = buf_push(made, 48 + number / 10 % 10)
    in
        buf_push(made, 48 + number % 10)
    end

fn push_beside{n:nat | n <= SZ_MAX}(
    made: &Buf >> _,
    path: !BufN(n),
    use: BesideFor,
    number: BesideNumber
):<1> void = let
    val size = bufn_len(path)
    val start = name_start(path, size)
in
    if names_nothing(path, start, size) then
        ()
    else let
        val () = buf_append_range(made, path, 0, start)
        val () = buf_push_cstr(made, start_word(use))
        val () = push_hex(made, hash_of(path, start, size), HASH_DIGITS)
        val () = push_number(made, number)
    in
        buf_push_cstr(made, ".tmp")
    end
end

fn text_of(s: string):<1> Buf = let
    var text: Buf = buf_make(cstr_len(s))
    val () = buf_push_cstr(text, s)
in
    text
end

implement path_beside(path, use, number) = let
    val path = text_of(path)
    var made: Buf = buf_make(buf_len(path) + 64)
    val () = buf_index_borrow(path)
    val () = push_beside(made, path, use, number)
    val () = buf_unindex_borrow(path)
    val () = buf_free(path)
    val () = buf_terminate(made)
in
    made
end

(* ---- The unsaved copies ------------------------------------------------------------------------ *)

(* The end t moved back to the start of a character that would be cut there: a byte from 128 to 191 is one inside
   a character. *)
fun character_end{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t < n} .<t-f>. (
    b: !BufN(n),
    f: int(f),
    t: int(t)
):<> [r:nat | f <= r; r <= t] int(r) =
    if t <= f then
        t
    else let
        val byte = bufn_get(b, t)
    in
        if byte < 128 then
            t
        else if byte > 191 then
            t
        else
            character_end(b, f, t - 1)
    end

(* A byte a name on Windows may have; an '_' stands for any other, and for a space or a '.', which may not be
   the last. The hash tells two names apart that become one so. *)
fn name_byte(c: ByteValue):<> ByteValue =
    if c <= CHAR_SPACE then
        CHAR_UNDERLINE
    else
        case+ c of
        | 34 => CHAR_UNDERLINE
        | 42 => CHAR_UNDERLINE
        | 58 => CHAR_UNDERLINE
        | 60 => CHAR_UNDERLINE
        | 62 => CHAR_UNDERLINE
        | 63 => CHAR_UNDERLINE
        | 92 => CHAR_UNDERLINE
        | 124 => CHAR_UNDERLINE
        | _ => c

fun push_name{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    made: &Buf >> _,
    b: !BufN(n),
    i: int(i),
    t: int(t)
):<1> void =
    if i < t then let
        val c = bufn_get(b, i)
        val last = (if i + 1 = t then c = CHAR_DOT else false): bool
        val () = buf_push(made, if last then CHAR_UNDERLINE else name_byte(c))
    in
        push_name(made, b, i + 1, t)
    end

fn push_copy_name{n:nat | n <= SZ_MAX}(made: &Buf >> _, path: !BufN(n)):<1> void = let
    val size = bufn_len(path)
    val start = name_start(path, size)
    val () = push_hex(made, hash_of(path, 0, size), HASH_DIGITS)
    val () = buf_push(made, CHAR_UNDERLINE)
    val stop = (
        if size - start > COPY_NAME_BYTES then
            character_end(path, start, start + COPY_NAME_BYTES)
        else
            size
    ): [r:nat | r <= n] int(r)
in
    if start <= stop then
        push_name(made, path, start, stop)
    else
        ()
end

implement copy_name(path) = let
    val path = text_of(path)
    var made: Buf = buf_make(COPY_NAME_BYTES + 32)
    val () = buf_index_borrow(path)
    val () = push_copy_name(made, path)
    val () = buf_unindex_borrow(path)
    val () = buf_free(path)
    val () = buf_terminate(made)
in
    made
end
