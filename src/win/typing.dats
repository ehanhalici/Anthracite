#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/utf8_encoding.hats"
#include "win/private/symbol_numbers.hats"
#include "win/private/table_rows.hats"
#include "win/private/compose_rows.hats"

staload "mem.sats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/typing_state.sats"
staload "win/typing.sats"
staload "data_text/unicode/unicode_scalar.sats"

macdef STATE_COUNT = 1024

(* ---- The sequences ---- *)

(* A symbol in the 17 bits a row of the table has for it: symbols numbered as a character of the first plane come
   after the older ones. ~1 for any other, which no sequence has. *)
fn symbol_code(symbol: KeySymbol):<> [c:int | ~1 <= c; c < 131072] int(c) =
    if symbol < 65536 then
        symbol
    else if symbol < XK_UNICODE then
        ~1
    else if symbol < XK_UNICODE + 65536 then
        symbol - XK_UNICODE + 65536
    else
        ~1

(* What the table makes of a symbol after what was pressed; ~1 when no sequence goes on so. *)
fn compose_value(
    pressed: TypingState,
    code: natLt(131072)
):<> [v:int | ~1 <= v; v < 16777216] int(v) = let
    val r = row_of{COMPOSE_ROWS}(compose_keys(), COMPOSE_ROW_COUNT, pressed * 131072 + code)
in
    if r < 0 then
        ~1
    else
        digits4(compose_values(), 4 * r)
end

(* A value of the table below 0x110000 is the character the sequence types; from there on it is the number of a
   longer beginning, and from TEXTS on that of a text of several characters: the table has them as if they
   followed that number, the first after the code 0. *)
macdef BEGINNINGS = 0x110000
macdef TEXTS = 0x120000

(* ---- UTF-8 ---- *)

typedef TextCount = [n:nat | n < KEY_TEXT_BYTES] int(n)

(* The character in UTF-8 at the byte at of the text, and how many bytes the text has then. *)
fn char_put{a:nat | a + 4 < KEY_TEXT_BYTES}(
    text: !BufN(KEY_TEXT_BYTES),
    at: int(a),
    c: UnicodeScalar
):<!wrt> [n:nat | a < n; n <= a + 4] int(n) =
    if c < 0x80 then let
        val () = bufn_set(text, at, c)
    in
        at + 1
    end else if c < 0x800 then let
        val () = bufn_set(text, at, UTF8_TWO_BYTE_BASE + c / 64)
        val () = bufn_set(text, at + 1, UTF8_CONTINUATION_BASE + c % 64)
    in
        at + 2
    end else if c < 0x10000 then let
        val () = bufn_set(text, at, UTF8_THREE_BYTE_BASE + c / 4096)
        val () = bufn_set(text, at + 1, UTF8_CONTINUATION_BASE + (c / 64) % 64)
        val () = bufn_set(text, at + 2, UTF8_CONTINUATION_BASE + c % 64)
    in
        at + 3
    end else let
        val () = bufn_set(text, at, UTF8_FOUR_BYTE_BASE + c / 262144)
        val () = bufn_set(text, at + 1, UTF8_CONTINUATION_BASE + (c / 4096) % 64)
        val () = bufn_set(text, at + 2, UTF8_CONTINUATION_BASE + (c / 64) % 64)
        val () = bufn_set(text, at + 3, UTF8_CONTINUATION_BASE + c % 64)
    in
        at + 4
    end

(* The characters k and on of a text of the table; none has more than TEXT_CHARS. *)
stadef TEXT_CHARS = 8

fun chars_put{k,a:nat | k <= TEXT_CHARS; a <= 4 * k} .<TEXT_CHARS-k>. (
    text: !BufN(KEY_TEXT_BYTES),
    at: int(a),
    number: TypingState,
    k: int(k)
):<!wrt> TextCount =
    if k < 8 then let
        val c = compose_value(number, k)
    in
        if c < 0 then
            at
        else if c < BEGINNINGS then
            chars_put(text, char_put(text, at, c), number, k + 1)
        else
            at
    end else
        at

(* ---- A symbol by itself ---- *)

macdef DIGIT_TWO = 50
macdef DIGIT_THREE = 51
macdef DIGIT_SEVEN = 55
macdef DIGIT_EIGHT = 56
macdef CONTROL_LAST = 31

(* Control turns the letters and some marks of ASCII into the control characters of the terminals: 3 is
   Escape, and 4 to 7 the four after it. *)
fn controlled{c:nat | c < 128}(c: int(c)):<> [r:nat | r < 128] int(r) =
    if c >= CHAR_AT then
        (if c < CHAR_DEL then c % 32 else c)
    else if c = CHAR_SPACE orelse c = DIGIT_TWO then
        0
    else if c = CHAR_SLASH then
        CONTROL_LAST
    else if c = DIGIT_EIGHT then
        CHAR_DEL
    else if c < DIGIT_THREE then
        c
    else if c <= DIGIT_SEVEN then
        c - DIGIT_THREE + CHAR_ESC
    else
        c

(* The bytes the symbol types when it is in no sequence. *)
fn symbol_put(
    text: !BufN(KEY_TEXT_BYTES),
    symbol: KeySymbol,
    state: ModifierState
):<!wrt> TextCount = let
    val c = symbol_char(symbol)
    val mods = modifiers_told(state)
in
    if c = 0 then
        0
    else if c >= 128 then
        char_put(text, 0, c)
    else if mods.ctrl then
        char_put(text, 0, controlled(c))
    else
        char_put(text, 0, c)
end

(* ---- One key more ---- *)

(* A modifier alone is no key of a sequence: a capital may follow an accent. *)
fn is_modifier(symbol: KeySymbol):<> bool =
    if symbol >= XK_Shift_L then
        symbol <= XK_Hyper_R
    else if symbol >= XK_Mode_switch then
        symbol <= XK_Num_Lock
    else
        symbol >= XK_ISO_Lock andalso symbol <= XK_ISO_Last_Group_Lock

implement typing_none() = 0

(* A key no sequence goes on with: it is itself when none has begun, else that one is given up. *)
fn typing_apart(
    typing: &Typing >> _,
    symbol: KeySymbol,
    state: ModifierState,
    text: !BufN(KEY_TEXT_BYTES)
):<!wrt> [n:nat | n < KEY_TEXT_BYTES] @(TypingStep, int(n)) =
    if typing = 0 then let
        val n = symbol_put(text, symbol, state)
    in
        @(TypingDone(), n)
    end else let
        val () = typing := 0
    in
        @(TypingHeld(), 0)
    end

(* What the table makes of the next symbol. *)
fn next_value(typing: Typing, symbol: KeySymbol):<> [v:int | ~1 <= v; v < 16777216] int(v) = let
    val code = symbol_code(symbol)
in
    if code < 0 then
        ~1
    else
        compose_value(typing, code)
end

implement typing_key(typing, symbol, state, text) =
    if is_modifier(symbol) then
        @(TypingDone(), 0)
    else let
        val value = next_value(typing, symbol)
    in
        if value < 0 then
            typing_apart(typing, symbol, state, text)
        else if value < BEGINNINGS then let
            val () = typing := 0
            val n = char_put(text, 0, value)
        in
            @(TypingDone(), n)
        end else if value < TEXTS then let
            val () = typing := value % STATE_COUNT
        in
            @(TypingHeld(), 0)
        end else let
            val () = typing := 0
            val n = chars_put(text, 0, value % STATE_COUNT, 0)
        in
            @(TypingDone(), n)
        end
    end
