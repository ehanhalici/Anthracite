(* What the keys type (win/typing.sats) and what a symbol is (win/key_symbol.sats), against the answers of
   libxkbcommon in tests/win/data:
   - the character of every symbol below 2^16, and of those numbered by their character;
   - every beginning of a sequence of dead keys, Multi_key and letters that the table has, and after it every
     symbol any sequence has: a longer beginning, the character or the characters typed, or nothing at all
     when the sequence is given up; a modifier pressed in between changes nothing;
   - with Control the control characters of ASCII;
   - characters of one to four bytes. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
#include "./keyboard_data.hats"
staload "win/input.sats"
staload "win/key_symbol.sats"
staload "win/typing.sats"

#define UNICODE_SYMBOLS 0x1000000

(* ---- Characters ---- *)

(* The symbols from s on; the row of the data at i is the next that has a character. *)
fun chars_wrong{n:nat}{s:nat | s <= 65536} .<65536-s>. (
    data: !BufN(n),
    i: Nat,
    s: int(s),
    wrong: Nat
): Nat =
    if s < 65536 then let
        val listed = s > 0 andalso word_at(data, i) = s
        val expected = (if listed then word_at(data, i + 2) else 0): Nat
        val told = symbol_char(s)
        val ok = told = expected
        val () =
            if not(ok) then
                println!(
                    "event=symbol_char_wrong symbol=",
                    s,
                    " char=",
                    told,
                    " expected=",
                    expected
                )
    in
        chars_wrong(data, (if listed then i + 4 else i), s + 1, wrong + test_miss(ok))
    end else
        wrong + test_miss(i = bufn_len(data))

(* A symbol of a character's number is that character, but for the halves of a pair and what lies beyond the
   last. *)
fun numbered_wrong{c:nat | c <= 1200000} .<1200000-c>. (c: int(c), wrong: Nat): Nat =
    if c < 1200000 then let
        val is_char = c < 0xD800 orelse (c > 0xDFFF andalso c <= 0x10FFFF)
        val expected = (if is_char then c else 0): Nat
    in
        numbered_wrong(c + 1, wrong + test_miss(symbol_char(UNICODE_SYMBOLS + c) = expected))
    end else
        wrong

(* ---- Sequences ---- *)

(* Presses the symbols of a beginning, whose numbers are at i, count of them: each must be held. *)
fun pressed_wrong{n:nat}{k:nat} .<k>. (
    data: !BufN(n),
    symbols: Nat,
    i: Nat,
    count: int(k),
    typing: &Typing >> _,
    text: !BufN(KEY_TEXT_BYTES),
    wrong: Nat
): Nat =
    if count > 0 then let
        val symbol = long_at(data, symbols + 4 * word_at(data, i))
        val (step, typed) = typing_key(typing, symbol, 0, text)
        val held = (
            case+ step of
              TypingHeld() => typed = 0
            | TypingDone() => false
        ): bool
    in
        pressed_wrong(data, symbols, i + 2, count - 1, typing, text, wrong + test_miss(held))
    end else
        wrong

(* After a beginning a modifier types nothing and gives nothing up. *)
fun modifiers_wrong{n:nat}{k:nat} .<k>. (
    data: !BufN(n),
    i: Nat,
    count: int(k),
    typing: Typing,
    text: !BufN(KEY_TEXT_BYTES),
    wrong: Nat
): Nat =
    if count > 0 then let
        var after: Typing = typing
        val (_, typed) = typing_key(after, long_at(data, i), 0, text)
        val ok = after = typing andalso typed = 0
    in
        modifiers_wrong(data, i + 4, count - 1, typing, text, wrong + test_miss(ok))
    end else
        wrong

(* The answer of a symbol the beginning goes on with: at + 2 says whether it ends the sequence, and then come the
   bytes typed. An end is as if nothing had been pressed. *)
fn edge_ok{n,k:nat | k < KEY_TEXT_BYTES}(
    data: !BufN(n),
    at: Nat,
    step: TypingStep,
    after: Typing,
    text: !BufN(KEY_TEXT_BYTES),
    typed: int(k)
): bool =
    case+ step of
    | TypingHeld() => byte_at(data, at + 2) = 0 andalso typed = 0 andalso after <> typing_none()
    | TypingDone() =>
        byte_at(data, at + 2) = 1
            andalso typed = byte_at(data, at + 3)
            andalso after = typing_none()
            andalso bytes_same(data, at + 4, text, typed, 0)

(* The answer of any other symbol: with nothing pressed before it the symbol itself, else nothing. *)
fn other_ok{k:nat | k < KEY_TEXT_BYTES}(
    before: Typing,
    symbol: KeySymbol,
    step: TypingStep,
    after: Typing,
    typed: int(k)
): bool =
    case+ step of
    | TypingHeld() => before <> typing_none() andalso typed = 0 andalso after = typing_none()
    | TypingDone() =>
        before = typing_none()
            andalso after = typing_none()
            andalso (
                if symbol_char(symbol) = 0 then
                    typed = 0
                else
                    typed > 0
            )

(* The symbols from s on after a beginning; at is the place of the next one it goes on with. The place after the
   last of them. *)
fun edges_wrong{n:nat}{s,c:nat | s <= c} .<c-s>. (
    data: !BufN(n),
    symbols: Nat,
    s: int(s),
    count: int(c),
    at: Nat,
    edges: Nat,
    typing: Typing,
    text: !BufN(KEY_TEXT_BYTES),
    wrong: Nat
): @(Nat, Nat) =
    if s < count then let
        val symbol = long_at(data, symbols + 4 * s)
        var after: Typing = typing
        val (step, typed) = typing_key(after, symbol, 0, text)
        val listed = edges > 0 andalso word_at(data, at) = s
        val ok = (
            if listed then
                edge_ok(data, at, step, after, text, typed)
            else
                other_ok(typing, symbol, step, after, typed)
        ): bool
        val () =
            if not(ok) then
                println!("event=typing_wrong after=", typing, " symbol=", symbol, " bytes=", typed)
        val next = (
            if listed then
                at + 4 + byte_at(data, at + 3)
            else
                at
        ): Nat
        val left = (
            if edges > 0 then
                (if listed then edges - 1 else edges)
            else
                0
        ): Nat
    in
        edges_wrong(data, symbols, s + 1, count, next, left, typing, text, wrong + test_miss(ok))
    end else
        @(at, wrong + test_miss(edges = 0))

fun beginnings_wrong{n:nat}{k:nat} .<k>. (
    data: !BufN(n),
    at: Nat,
    count: int(k),
    text: !BufN(KEY_TEXT_BYTES),
    wrong: Nat
): Nat =
    if count > 0 then let
        val modifiers = word_at(data, 0)
        val symbols = 6 + 4 * modifiers
        val length = byte_at(data, at)
        var typing: Typing = typing_none()
        val pressed = pressed_wrong(data, symbols, at + 1, length, typing, text, wrong)
        val passed = modifiers_wrong(data, 6, modifiers, typing, text, pressed)
        val from = at + 1 + 2 * length
        val (next, sum) = edges_wrong(
            data,
            symbols,
            0,
            word_at(data, 2),
            from + 2,
            word_at(data, from),
            typing,
            text,
            passed
        )
    in
        beginnings_wrong(data, next, count - 1, text, sum)
    end else
        wrong + test_miss(at = bufn_len(data))

(* ---- Single keys ---- *)

(* What the symbol types under the state: the first byte, 256 of the second, and how many. *)
fn typed_is(
    symbol: KeySymbol,
    state: ModifierState,
    count: int,
    b0: int,
    b1: int,
    b2: int,
    b3: int
): Nat = let
    val text = bufn_make(KEY_TEXT_BYTES)
    val () = bufn_set(text, 0, 0)
    val () = bufn_set(text, 1, 0)
    val () = bufn_set(text, 2, 0)
    val () = bufn_set(text, 3, 0)
    var typing: Typing = typing_none()
    val (_, typed) = typing_key(typing, symbol, state, text)
    val ok =
        typed = count
            andalso bufn_get(text, 0) = b0
            andalso bufn_get(text, 1) = b1
            andalso bufn_get(text, 2) = b2
            andalso bufn_get(text, 3) = b3
    val () = bufn_free(text)
    val () =
        if not(ok) then
            println!("event=typed_wrong symbol=", symbol, " state=", state, " bytes=", typed)
in
    test_miss(ok)
end

fn singles_wrong(): Nat = let
    (* a, A, Ctrl+a, Ctrl+space, Ctrl+2, Ctrl+3, Ctrl+8, Ctrl+slash, Ctrl+1, Ctrl+ş *)
    val a = typed_is(0x61, 0, 1, 0x61, 0, 0, 0) + typed_is(0x41, 1, 1, 0x41, 0, 0, 0)
    val b = typed_is(0x61, 4, 1, 1, 0, 0, 0) + typed_is(0x20, 4, 1, 0, 0, 0, 0)
    val c = typed_is(0x32, 4, 1, 0, 0, 0, 0) + typed_is(0x33, 4, 1, 27, 0, 0, 0)
    val d = typed_is(0x38, 4, 1, 127, 0, 0, 0) + typed_is(0x2F, 4, 1, 31, 0, 0, 0)
    val e = typed_is(0x31, 4, 1, 0x31, 0, 0, 0) + typed_is(0x1BA, 4, 2, 0xC5, 0x9F, 0, 0)
    (* the euro sign, a character beyond the first plane, Return, a symbol without a character *)
    val f =
        typed_is(0x20AC, 0, 3, 0xE2, 0x82, 0xAC, 0)
            + typed_is(0x101F600, 0, 4, 0xF0, 0x9F, 0x98, 0x80)
    val g = typed_is(0xFF0D, 0, 1, 13, 0, 0, 0) + typed_is(0xFFBE, 0, 0, 0, 0, 0, 0)
in
    a + b + c + d + e + f + g
end

implement main() = let
    val live = mem_live()
    val characters = data_read("characters")
    val chars = chars_wrong(characters, 2, 0, 0) + numbered_wrong(0, 0)
    val () = bufn_free(characters)
    val () = println!("event=symbol_char_contract symbols=", 65536 + 1200000, " errors=", chars)
    val sequences = data_read("sequences")
    val text = bufn_make(KEY_TEXT_BYTES)
    val first = 6 + 4 * (word_at(sequences, 0) + word_at(sequences, 2))
    val beginnings = word_at(sequences, 4)
    val typed = beginnings_wrong(sequences, first, beginnings, text, 0) + test_miss(beginnings > 0)
    val () = println!(
        "event=typing_contract beginnings=",
        beginnings,
        " symbols=",
        word_at(sequences, 2),
        " errors=",
        typed
    )
    val () = bufn_free(text)
    val () = bufn_free(sequences)
    val singles = singles_wrong()
    val () = println!("event=typed_contract errors=", singles)
    val left = test_miss(mem_live() = live)
in
    if chars + typed + singles + left = 0 then
        0
    else
        1
end
