#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "os/cstr.sats"
staload "win/private/keymap_text.sats"

(* ---- Bytes ---- *)

fn is_word_byte(c: ByteValue):<> bool =
    if c >= CHAR_LOWER_A then
        c <= CHAR_LOWER_Z
    else if c >= CHAR_UPPER_A then
        c <= CHAR_UPPER_Z orelse c = CHAR_UNDERSCORE
    else
        c >= CHAR_ZERO andalso c <= CHAR_NINE

(* The end of the run of word bytes that i is in. *)
fun word_end{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> [j:nat | i <= j; j <= e] int(j) =
    if i < e then (
        if is_word_byte(bufn_get(text, i)) then
            word_end(text, i + 1, e)
        else
            i
    ) else
        i

(* The end of the line i is in: comments go to it. *)
fun line_end{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> [j:nat | i <= j; j <= e] int(j) =
    if i < e then (
        if bufn_get(text, i) = CHAR_LF then
            i
        else
            line_end(text, i + 1, e)
    ) else
        i

fn is_comment{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i < e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    c: ByteValue
):<> bool =
    if c = CHAR_HASH then
        true
    else if c = CHAR_SLASH then (
        if i + 1 < e then
            bufn_get(text, i + 1) = CHAR_SLASH
        else
            false
    ) else
        false

(* The first byte that is neither blank (a control character is) nor in a comment. *)
fun word_start{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> [j:nat | i <= j; j <= e] int(j) =
    if i < e then let
        val c = bufn_get(text, i)
    in
        if c <= CHAR_SPACE then
            word_start(text, i + 1, e)
        else if is_comment(text, i, e, c) then
            word_start(text, line_end(text, i + 1, e), e)
        else
            i
    end else
        i

(* Where close is, from i on; e when it is not. A byte after a backslash does not close. *)
fun closed_at{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    close: ByteValue
):<> [j:nat | i <= j; j <= e] int(j) =
    if i < e then let
        val c = bufn_get(text, i)
    in
        if c = close then
            i
        else if c <> CHAR_BACKSLASH then
            closed_at(text, i + 1, e, close)
        else if i + 1 < e then
            closed_at(text, i + 2, e, close)
        else
            e
    end else
        i

(* ---- Words ---- *)

(* The word between the delimiter at i and close. *)
fn delimited{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i < e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    close: ByteValue,
    kind: TokenKind
):<> Token(i, e) = let
    val j = closed_at(text, i + 1, e, close)
in
    if j < e then
        @{kind = kind, mark = 0, at = i + 1, size = j - (i + 1), next = j + 1}
    else
        @{kind = TokenBroken(), mark = 0, at = i, size = 0, next = e}
end

implement token(text, i0, e) = let
    val i = word_start(text, i0, e)
in
    if i < e then let
        val c = bufn_get(text, i)
    in
        if is_word_byte(c) then let
            val j = word_end(text, i + 1, e)
        in
            @{kind = TokenWord(), mark = 0, at = i, size = j - i, next = j}
        end else if c = CHAR_LT then
            delimited(text, i, e, CHAR_GT, TokenKey())
        else if c = CHAR_QUOTE then
            delimited(text, i, e, CHAR_QUOTE, TokenText())
        else
            @{kind = TokenMark(), mark = c, at = i, size = 1, next = i + 1}
    end else
        @{kind = TokenEnd(), mark = 0, at = e, size = 0, next = e}
end

fn is_opening(c: ByteValue):<> bool =
    c = CHAR_LBRACE orelse c = CHAR_LBRACKET orelse c = CHAR_LPAREN

fn is_closing(c: ByteValue):<> bool =
    c = CHAR_RBRACE orelse c = CHAR_RBRACKET orelse c = CHAR_RPAREN

(* One bracket fewer; a closing bracket that nothing opened changes nothing. *)
fn shallower{d:nat}(depth: int(d)):<> [r:nat | r <= d] int(r) = if depth > 0 then depth - 1 else 0

(* depth: how many brackets opened since the span's start are open at i, each a byte before i. *)
fun mark_outside{m,e:nat | e <= m; m <= SZ_MAX}{i,d:nat | i <= e; d <= i} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    stop: ByteValue,
    depth: int(d)
):<> Stop(i, e) =
    if i < e then let
        val word = token(text, i, e)
        val c = word.mark
    in
        if c = stop andalso depth = 0 then
            @{at = word.at, next = word.next}
        else if is_opening(c) then
            mark_outside(text, word.next, e, stop, depth + 1)
        else if is_closing(c) then
            mark_outside(text, word.next, e, stop, shallower(depth))
        else
            mark_outside(text, word.next, e, stop, depth)
    end else
        @{at = e, next = e}

implement mark_after(text, i, e, stop) = mark_outside(text, i, e, stop, 0)

(* ---- What a word is ---- *)

fn folded(c: ByteValue):<> ByteValue =
    if c < CHAR_UPPER_A then
        c
    else if c <= CHAR_UPPER_Z then
        c + 32
    else
        c

fun word_from{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}{k,j:nat | j <= l; j <= k} .<l-j>. (
    text: !BufN(m),
    at: int(a),
    size: int(l),
    name: string(k),
    j: int(j)
):<> bool =
    if string_is_atend(name, j) then
        j = size
    else if j < size then (
        if folded(bufn_get(text, at + j)) = str_byte(name, j) then
            word_from(text, at, size, name, j + 1)
        else
            false
    ) else
        false

implement word_is(text, at, size, name) = word_from(text, at, size, name, 0)

implement word_is_yes(text, at, size) =
    word_is(text, at, size, "true")
        orelse word_is(text, at, size, "yes")
        orelse word_is(text, at, size, "on")
        orelse word_is(text, at, size, "1")

fun same_from{m:nat | m <= SZ_MAX}{a,b,l,j:nat | a + l <= m; b + l <= m; j <= l} .<l-j>. (
    text: !BufN(m),
    at: int(a),
    at2: int(b),
    size: int(l),
    j: int(j)
):<> bool =
    if j < size then (
        if bufn_get(text, at + j) = bufn_get(text, at2 + j) then
            same_from(text, at, at2, size, j + 1)
        else
            false
    ) else
        true

implement words_same(text, at, size, at2, size2) =
    if size = size2 then
        same_from(text, at, at2, size, 0)
    else
        false

(* ---- Numbers ---- *)

(* The value of a digit of sixteens; 16 for a byte that is none. *)
fn digit_value(c: ByteValue):<> natLte(16) =
    if c < CHAR_ZERO then
        16
    else if c <= CHAR_NINE then
        c - CHAR_ZERO
    else if c < CHAR_UPPER_A then
        16
    else if c <= 70 then
        c - 55
    else if c < CHAR_LOWER_A then
        16
    else if c <= CHAR_LOWER_F then
        c - 87
    else
        16

(* The digits from j on, after those that make v. *)
fun number_from
    {m:nat | m <= SZ_MAX}
    {a,l:nat | a + l <= m}
    {j:nat | j <= l}
    {b:int | b == 10 || b == 16}
    .<l-j>.
(
    text: !BufN(m),
    at: int(a),
    size: int(l),
    base: int(b),
    j: int(j),
    v: natLt(134217728)
):<> NumberRead =
    if j < size then let
        val d = digit_value(bufn_get(text, at + j))
    in
        if d >= base then
            ~1
        else let
            val more = (if base = 16 then 16 * v + d else 10 * v + d): Nat
        in
            if j + 1 = size then
                more
            else if more < 134217728 then
                number_from(text, at, size, base, j + 1, more)
            else
                ~1
        end
    end else
        ~1

implement hex_number(text, at, size) = number_from(text, at, size, 16, 0, 0)

implement word_number(text, at, size) =
    if size > 2 then (
        if bufn_get(text, at) = CHAR_ZERO andalso folded(bufn_get(text, at + 1)) = CHAR_LOWER_X then
            hex_number(text, at + 2, size - 2)
        else
            number_from(text, at, size, 10, 0, 0)
    ) else
        number_from(text, at, size, 10, 0, 0)
