#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_win/base/command_line.sats"

macdef CHAR_TAB = 9
macdef CHAR_SPACE = 32
macdef CHAR_QUOTE = 34
macdef CHAR_MINUS = 45
macdef CHAR_SLASH = 47
macdef CHAR_BACKSLASH = 92

fn byte_at{i:nat | i < LINE_BYTES}(line: &LineBytes, i: int(i)):<> ByteValue = byte_nat(line.[i])

fn byte_put{i:nat | i < LINE_BYTES}(line: &LineBytes, i: int(i), c: ByteValue):<!wrt> void =
    line.[i] := byte_of_int(c)

fn is_blank(c: ByteValue):<> bool = if c = CHAR_SPACE then true else c = CHAR_TAB

(* ---- The program ---------------------------------------------------------------------------- *)

(* Both answer where the word ended: at the '"' or the blank behind it, or at the end of the line. A 0 is put
   behind the word's last byte. *)
fun quoted_program{s:nat | s < LINE_BYTES}{i:pos | i <= s} .<s-i>. (
    line: &LineBytes,
    size: int(s),
    i: int(i)
):<!wrt> [r:nat | r <= s] int(r) =
    if i >= size then let
        val () = byte_put(line, i, 0)
    in
        i
    end else if byte_at(line, i) = CHAR_QUOTE then let
        val () = byte_put(line, i, 0)
    in
        i
    end else
        quoted_program(line, size, i + 1)

fun plain_program{s:nat | s < LINE_BYTES}{i:nat | i <= s} .<s-i>. (
    line: &LineBytes,
    size: int(s),
    i: int(i)
):<!wrt> [r:nat | r <= s] int(r) =
    if i >= size then let
        val () = byte_put(line, i, 0)
    in
        i
    end else if is_blank(byte_at(line, i)) then let
        val () = byte_put(line, i, 0)
    in
        i
    end else
        plain_program(line, size, i + 1)

(* ---- The other words -------------------------------------------------------------------------- *)

(* What the quotes read so far say: 1 inside a quoted part, 0 outside. *)
typedef Quotes = natLt(3)

(* Where the reading goes on, where the next byte of the word goes, and the quotes. *)
typedef Reading(s:int) = [i,d:nat | d <= i; i <= s] @{
    read = int(i),
    written = int(d),
    quotes = Quotes
}

(* The '"' that follow one: of three in a row the last is one of the word. *)
fun quotes_read{s:nat | s < LINE_BYTES}{i,d:nat | d <= i; i <= s} .<s-i>. (
    line: &LineBytes,
    size: int(s),
    i: int(i),
    d: int(d),
    q: Quotes
):<!wrt> Reading(s) =
    if i >= size then
        @{read = i, written = d, quotes = (if q = 2 then 0 else q)}
    else if byte_at(line, i) <> CHAR_QUOTE then
        @{read = i, written = d, quotes = (if q = 2 then 0 else q)}
    else if q >= 2 then let
        val () = byte_put(line, d, CHAR_QUOTE)
    in
        quotes_read(line, size, i + 1, d + 1, 0)
    end else
        quotes_read(line, size, i + 1, d, q + 1)

(* A '"' at i, with b '\' before it that stand at the end of what is written. *)
fn quote_read{s:nat | s < LINE_BYTES}{i,d,b:nat | b <= d; d <= i; i < s}(
    line: &LineBytes,
    size: int(s),
    i: int(i),
    d: int(d),
    b: int(b),
    q: Quotes
):<!wrt> Reading(s) =
    if b % 2 = 0 then let
        val d = d - b / 2
    in
        if q >= 2 then
            (* never: two quotes are none once they are read *)
            quotes_read(line, size, i + 1, d, 0)
        else
            quotes_read(line, size, i + 1, d, q + 1)
    end else let
        val d = d - b / 2 - 1
    in
        if d < 0 then
            (* never: b is odd, so half of it and one more are at most b *)
            quotes_read(line, size, i + 1, 0, q)
        else let
            val () = byte_put(line, d, CHAR_QUOTE)
        in
            quotes_read(line, size, i + 1, d + 1, q)
        end
    end

(* The word whose bytes are read from i on and written from d on; b is how many '\' were written last. Answers
   where it ended, and puts a 0 behind it. *)
fun word_read{s:nat | s < LINE_BYTES}{i,d,b:nat | b <= d; d <= i; i <= s} .<s-i>. (
    line: &LineBytes,
    size: int(s),
    i: int(i),
    d: int(d),
    b: int(b),
    q: Quotes
):<!wrt> [r:nat | i <= r; r <= s] int(r) =
    if i >= size then let
        val () = byte_put(line, d, 0)
    in
        i
    end else let
        val c = byte_at(line, i)
        val ends = (if q = 0 then is_blank(c) else false): bool
    in
        if ends then let
            val () = byte_put(line, d, 0)
        in
            i
        end else if c = CHAR_BACKSLASH then let
            val () = byte_put(line, d, c)
        in
            word_read(line, size, i + 1, d + 1, b + 1, q)
        end else if c = CHAR_QUOTE then let
            val next = quote_read(line, size, i, d, b, q)
            val read = next.read
            val written = next.written
        in
            if read > i then
                word_read(line, size, read, written, 0, next.quotes)
            else
                i
        end else let
            val () = byte_put(line, d, c)
        in
            word_read(line, size, i + 1, d + 1, 0, q)
        end
    end

fun blanks_passed{s:nat | s < LINE_BYTES}{i:nat | i <= s} .<s-i>. (
    line: &LineBytes,
    size: int(s),
    i: int(i)
):<> [r:nat | i <= r; r <= s] int(r) =
    if i >= size then
        i
    else if is_blank(byte_at(line, i)) then
        blanks_passed(line, size, i + 1)
    else
        i

(* The words from i on, k of them before. *)
fun words_from{s:nat | s < LINE_BYTES}{i:nat | i <= s}{k:nat | k <= WORDS_MAX} .<WORDS_MAX-k>. (
    line: &LineBytes,
    size: int(s),
    starts: &WordStarts,
    i: int(i),
    k: int(k)
):<!wrt> natLte(WORDS_MAX) = let
    val i = blanks_passed(line, size, i)
in
    if k >= WORDS_MAX then
        k
    else if i >= size then
        k
    else let
        val () = starts.[k] := i
        val e = word_read(line, size, i, i, 0, 0)
    in
        if e < size then
            words_from(line, size, starts, e + 1, k + 1)
        else
            k + 1
    end
end

implement command_words(line, size, starts) =
    if size = 0 then
        0
    else let
        val quoted = byte_at(line, 0) = CHAR_QUOTE
        val () = starts.[0] := (if quoted then 1 else 0)
        val e = (
            if quoted then
                quoted_program(line, size, 1)
            else
                plain_program(line, size, 0)
        ): natLte(LINE_BYTES)
    in
        if e < size then
            words_from(line, size, starts, e + 1, 1)
        else
            1
    end

(* ---- One word ------------------------------------------------------------------------------------- *)

fun slashes_put{i:nat | i <= LINE_BYTES} .<LINE_BYTES-i>. (
    line: &LineBytes,
    i: int(i)
):<!wrt> void =
    if i < LINE_BYTES then let
        val c = byte_at(line, i)
    in
        if c > 0 then let
            val () = if c = CHAR_BACKSLASH then byte_put(line, i, CHAR_SLASH)
        in
            slashes_put(line, i + 1)
        end
    end

implement word_as_path(line, start) =
    if byte_at(line, start) <> CHAR_MINUS then slashes_put(line, start)

fun end_from{s,i:nat | s <= i; i <= LINE_BYTES} .<LINE_BYTES-i>. (
    line: &LineBytes,
    s: int(s),
    i: int(i)
):<> [n:nat | s + n <= LINE_BYTES] int(n) =
    if i >= LINE_BYTES then
        i - s
    else if byte_at(line, i) = 0 then
        i - s
    else
        end_from(line, s, i + 1)

implement word_size(line, start) = end_from(line, start, start)
