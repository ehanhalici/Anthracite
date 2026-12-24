#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os/beside_names.sats"

macdef CHAR_MINUS = 45
macdef CHAR_DOT = 46
macdef CHAR_SLASH = 47

macdef HASH_DIGITS = 16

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

implement push_hash(made, b, f, t) = push_hex(made, hash_of(b, f, t), HASH_DIGITS)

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

implement last_part(b) = name_start(b, bufn_len(b))

(* A byte from 128 to 191 is one inside a character. *)
fun character_from{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t < n} .<t-f>. (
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
            character_from(b, f, t - 1)
    end

implement character_start(b, f, t) = character_from(b, f, t)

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

(* ---- The name made ---------------------------------------------------------------------------- *)

macdef LAST_WORD = ".tmp"

fn first_word(use: BesideFor):<> string =
    case+ use of
    | BesideNew() => ".anthracite-new-"
    | BesideStaged() => ".anthracite-staged-"
    | BesideOld() => ".anthracite-old-"

fn push_number(made: &Buf >> _, number: BesideNumber):<1> void = let
    val () = buf_push(made, 48 + number / 100)
    val () = buf_push(made, 48 + number / 10 % 10)
in
    buf_push(made, 48 + number % 10)
end

(* Where the part of the name that is kept ends. *)
fn kept_end{n:nat | n <= SZ_MAX}{f,t:nat | f <= t; t <= n}(
    b: !BufN(n),
    f: int(f),
    size: int(t)
):<> [r:nat | f <= r; r <= t] int(r) =
    if size - f > BESIDE_NAME_BYTES then
        character_start(b, f, f + BESIDE_NAME_BYTES)
    else
        size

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
        val stop = kept_end(path, start, size)
        val () = buf_append_range(made, path, 0, start)
        val () = buf_push_cstr(made, first_word(use))
        val () = push_hash(made, path, start, size)
        val () = buf_push(made, CHAR_MINUS)
        val () = push_number(made, number)
        val () = buf_push(made, CHAR_MINUS)
        val () = buf_append_range(made, path, start, stop - start)
    in
        buf_push_cstr(made, LAST_WORD)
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

(* ---- The name read ---------------------------------------------------------------------------- *)

(* Behind the first word: the hash and a '-', the number and a '-', the name, the last word. *)
stadef FIRST_WORD_MAX = 32

macdef FIRST_WORD_MAX = 32
macdef NUMBER_AT = 17
macdef NAME_AT = 21

(* A name shorter than this is whole: a longer one lost at least one of its bytes, and a cut takes no more than the
   three of a character with it. *)
macdef SURELY_WHOLE_BYTES = 197

fn digit_at{k:int}(name: !Buf, at: int(k)):<> [d:int | d >= ~1; d < 10] int(d) = let
    val byte = buf_peek(name, at)
in
    if byte < 48 then
        ~1
    else if byte > 57 then
        ~1
    else
        byte - 48
end

fun all_hex{k,t:nat | k <= t; t <= SZ_MAX} .<t-k>. (name: !Buf, at: int(k), stop: int(t)):<> bool =
    if at >= stop then
        true
    else let
        val byte = buf_peek(name, at)
        val hex = (
            if byte < 48 then
                false
            else if byte <= 57 then
                true
            else if byte < 97 then
                false
            else
                byte <= 102
        ): bool
    in
        if hex then all_hex(name, at + 1, stop) else false
    end

(* Whether name is the one made for kept, whose hash is at at. The hash of a name that was cut cannot be made again:
   there it is enough that it is one. *)
fn is_made_for{h:nat | h <= FIRST_WORD_MAX}(
    name: !Buf,
    kept: !Buf,
    use: BesideFor,
    number: BesideNumber,
    at: int(h)
):<1> bool = let
    val made = path_beside(buf_cstr(kept), use, number)
    val size = buf_len(made)
    val past = at + HASH_DIGITS
    val same = (
        if buf_len(name) <> size then
            false
        else if not(buf_range_eq(name, past, made, past, size - past)) then
            false
        else if buf_len(kept) < SURELY_WHOLE_BYTES then
            buf_range_eq(name, at, made, at, HASH_DIGITS)
        else
            all_hex(name, at, past)
    ): bool
    val () = buf_free(made)
in
    same
end

fn text_between{f,t:int}(name: !Buf, from: int(f), stop: int(t)):<1> Buf = let
    var text: Buf = buf_make(BESIDE_NAME_BYTES)
    val () = buf_push_cstr_range(text, buf_cstr(name), from, stop)
    val () = buf_terminate(text)
in
    text
end

(* The name after its first word, which ends at at. *)
fn read_behind{h:nat | h <= FIRST_WORD_MAX}(
    name: !Buf,
    use: BesideFor,
    at: int(h)
):<1> BesideRead = let
    val a = digit_at(name, at + NUMBER_AT)
    val b = digit_at(name, at + NUMBER_AT + 1)
    val c = digit_at(name, at + NUMBER_AT + 2)
    val first = at + NAME_AT
    val stop = buf_len(name) - cstr_len(LAST_WORD)
in
    if a < 0 then
        BesideIsNot()
    else if b < 0 then
        BesideIsNot()
    else if c < 0 then
        BesideIsNot()
    else if stop <= first then
        BesideIsNot()
    else let
        val kept = text_between(name, first, stop)
    in
        if is_made_for(name, kept, use, 100 * a + 10 * b + c, at) then
            BesideIs(use, kept)
        else let
            val () = buf_free(kept)
        in
            BesideIsNot()
        end
    end
end

fn starts_as(name: !Buf, use: BesideFor):<1> bool = buf_has_str_at(name, 0, first_word(use))

fn read_for(name: !Buf, use: BesideFor):<1> BesideRead =
    read_behind(name, use, min(cstr_len(first_word(use)), FIRST_WORD_MAX))

implement beside_read(name) = let
    val () = buf_terminate(name)
in
    if starts_as(name, BesideNew()) then
        read_for(name, BesideNew())
    else if starts_as(name, BesideStaged()) then
        read_for(name, BesideStaged())
    else if starts_as(name, BesideOld()) then
        read_for(name, BesideOld())
    else
        BesideIsNot()
end
