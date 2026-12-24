#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/table_rows.hats"
#include "win/private/name_rows.hats"
#include "win/private/symbol_numbers.hats"

staload "win/private/keymap_text.sats"
staload "win/private/symbol_names.sats"

(* The byte p of the names; a space ends a name. *)
fn name_byte(p: Nat):<> ByteValue =
    if p < NAME_BYTE_COUNT then
        str_byte(name_text(), p)
    else
        CHAR_SPACE

datatype NameOrder =
    | NameBefore
    | NameSame
    | NameAfter

(* The order of the word from its byte j on against the name from p on: a word another goes on from is
   before it. *)
fun name_order
    {m:nat | m <= SZ_MAX}
    {a,l:nat | a + l <= m}
    {j,p:nat | j <= l; p <= 262144 + j}
    .<l-j>.
(text: !BufN(m), at: int(a), size: int(l), j: int(j), p: int(p)):<> NameOrder = let
    val name = name_byte(p)
in
    if j < size then let
        val word = bufn_get(text, at + j)
    in
        if name = CHAR_SPACE then
            NameAfter()
        else if word < name then
            NameBefore()
        else if word > name then
            NameAfter()
        else
            name_order(text, at, size, j + 1, p + 1)
    end else if name = CHAR_SPACE then
        NameSame()
    else
        NameBefore()
end

(* The symbol of the word among the rows [lo, hi) of the names. *)
fun listed
    {m:nat | m <= SZ_MAX}
    {a,l:nat | a + l <= m}
    {lo,hi:nat | lo <= hi; hi <= NAME_ROWS}
    .<hi-lo>.
(text: !BufN(m), at: int(a), size: int(l), lo: int(lo), hi: int(hi)):<> SymbolRead =
    if lo < hi then let
        val mid = lo + (hi - lo) / 2
    in
        case+ name_order(text, at, size, 0, digits3(name_values(), 8 * mid)) of
        | NameBefore() => listed(text, at, size, lo, mid)
        | NameAfter() => listed(text, at, size, mid + 1, hi)
        | NameSame() => digits5(name_values(), 8 * mid + 3)
    end else
        ~1

macdef UNICODE_NAME = 85

(* U and the number of a character. A Latin-1 character has its own number as symbol, a control character
   has none by this name. *)
fn numbered{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> SymbolRead =
    if size < 2 then
        ~1
    else if bufn_get(text, at) <> UNICODE_NAME then
        ~1
    else let
        val c = hex_number(text, at + 1, size - 1)
    in
        if c < CHAR_SPACE then
            ~1
        else if c < 0x100 then
            (if c >= CHAR_DEL andalso c < 0xA0 then ~1 else c)
        else if c < 0x110000 then
            XK_UNICODE + c
        else
            ~1
    end

(* A number is the symbol of that number, one digit the symbol of the digit. *)
fn valued(v: NumberRead):<> SymbolRead =
    if v < 0 then
        ~1
    else if v < 10 then
        CHAR_ZERO + v
    else if v <= 0x1FFFFFFF then
        v
    else
        ~1

fn starts_with_digit{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> bool =
    if size = 0 then
        false
    else let
        val c = bufn_get(text, at)
    in
        c >= CHAR_ZERO andalso c <= CHAR_NINE
    end

implement symbol_named(text, at, size) =
    if starts_with_digit(text, at, size) then
        valued(word_number(text, at, size))
    else let
        val symbol = listed(text, at, size, 0, NAME_ROW_COUNT)
    in
        if symbol < 0 then
            numbered(text, at, size)
        else
            symbol
    end
