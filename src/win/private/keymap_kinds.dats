#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/byte_bits.hats"
#include "win/private/symbol_numbers.hats"

staload "mem.sats"
staload "win/key_symbol.sats"
staload "win/keymap_state.sats"
staload "win/private/keymap_text.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_modifiers.sats"
staload "win/private/symbol_tables.sats"
staload "win/private/keymap_kinds.sats"
#include "mem_array.hats"

macdef KIND_COUNT = 64
macdef LEVEL_COUNT = 64

(* The kinds a layout can have without its map naming one; the names a map gives them are fixed. *)
macdef KIND_FIRST = 0
macdef KIND_ONE_LEVEL = 1
macdef KIND_TWO_LEVEL = 2
macdef KIND_ALPHABETIC = 3
macdef KIND_KEYPAD = 4
macdef KIND_FOUR_LEVEL = 5
macdef KIND_FOUR_LEVEL_ALPHABETIC = 6
macdef KIND_FOUR_LEVEL_SEMIALPHABETIC = 7
macdef KIND_FOUR_LEVEL_KEYPAD = 8
macdef KIND_OTHERS = 9

(* ---- Names ---- *)

typedef KindRead = [k:int | ~1 <= k; k < KEY_KINDS] int(k)

implement kind_names_make{m}() =
    mem_array_make_elt<KindSlot(m)>(i2sz(KIND_COUNT), @{at = 0, size = 0})

implement kind_names_free{m}(kinds) = mem_array_free<KindSlot(m)>(kinds, i2sz(KIND_COUNT))

fn kind_fixed{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> KindRead =
    if word_is(text, at, size, "one_level") then
        KIND_ONE_LEVEL
    else if word_is(text, at, size, "two_level") then
        KIND_TWO_LEVEL
    else if word_is(text, at, size, "alphabetic") then
        KIND_ALPHABETIC
    else if word_is(text, at, size, "keypad") then
        KIND_KEYPAD
    else if word_is(text, at, size, "four_level") then
        KIND_FOUR_LEVEL
    else if word_is(text, at, size, "four_level_alphabetic") then
        KIND_FOUR_LEVEL_ALPHABETIC
    else if word_is(text, at, size, "four_level_semialphabetic") then
        KIND_FOUR_LEVEL_SEMIALPHABETIC
    else if word_is(text, at, size, "four_level_keypad") then
        KIND_FOUR_LEVEL_KEYPAD
    else
        ~1

(* The number that has the name, or the first free one: numbers are given in order, and a free one has the
   size 0 (no kind has an empty name). *)
fun kind_from{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}{k:nat | k <= KEY_KINDS} .<KEY_KINDS-k>. (
    kinds: !KindNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l),
    k: int(k)
):<> KindRead =
    if k < KIND_COUNT then let
        val slot = kinds[k]
    in
        if slot.size = 0 then
            k
        else if words_same(text, slot.at, slot.size, at, size) then
            k
        else
            kind_from(kinds, text, at, size, k + 1)
    end else
        ~1

fn kind_place{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    kinds: !KindNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> KindRead = let
    val fixed = kind_fixed(text, at, size)
in
    if fixed < 0 then
        kind_from(kinds, text, at, size, KIND_OTHERS)
    else
        fixed
end

implement kind_named{m}(kinds, text, at, size) = let
    val k = kind_place(kinds, text, at, size)
in
    if k < KIND_OTHERS then
        k
    else let
        val () = kinds[k] := @{at = at, size = size}
    in
        k
    end
end

(* The number a kind has already, ~1 when no key uses it. *)
fn kind_known{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    kinds: !KindNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> KindRead = let
    val k = kind_place(kinds, text, at, size)
in
    if k < KIND_OTHERS then
        k
    else let
        val slot = kinds[k]
    in
        if slot.size = 0 then ~1 else k
    end
end

(* ---- The kind of a layout that names none ---- *)

fn is_keypad(symbol: KeySymbol):<> bool = symbol >= XK_KP_Space andalso symbol <= XK_KP_Equal

implement kind_found(s1, s2, s3, s4, width) =
    if width <= 1 then
        KIND_ONE_LEVEL
    else if width > 4 then
        KIND_FIRST
    else if symbol_is_lower(s1) andalso symbol_is_upper(s2) then (
        if width = 2 then
            KIND_ALPHABETIC
        else if symbol_is_lower(s3) andalso symbol_is_upper(s4) then
            KIND_FOUR_LEVEL_ALPHABETIC
        else
            KIND_FOUR_LEVEL_SEMIALPHABETIC
    ) else if is_keypad(s1) orelse is_keypad(s2) then (
        if width = 2 then
            KIND_KEYPAD
        else
            KIND_FOUR_LEVEL_KEYPAD
    ) else if width = 2 then
        KIND_TWO_LEVEL
    else
        KIND_FOUR_LEVEL

(* ---- One kind ---- *)

(* What the statements of one kind say, for each set of real modifiers: the level it chooses, one more than its
   number (0: none said), and after these bytes, the modifiers it chooses by and still leaves to be used. *)
stadef CHOICE_BYTES = 512
vtypedef KindChoices = BufN(CHOICE_BYTES)

fun choices_clear{i:nat | i <= CHOICE_BYTES} .<CHOICE_BYTES-i>. (
    choices: !KindChoices,
    i: int(i)
):<!wrt> void =
    if i < 512 then let
        val () = bufn_set(choices, i, 0)
    in
        choices_clear(choices, i + 1)
    end

(* The byte of a level (KindLevels): Lock is left when it is on and not used up. *)
fn level_byte(state: ByteValue, choice: ByteValue, used: ByteValue):<> ByteValue = let
    val left = byte_without(state, used)
    val lock = (if (left / 2) % 2 = 1 then 64 else 0): natLte(64)
in
    if choice = 0 then
        lock
    else if choice <= LEVEL_COUNT then
        choice - 1 + lock
    else
        lock
end

(* The levels of the kind under every state from state on; mask is all it chooses by. *)
fun kind_painted{k:nat | k < KEY_KINDS}{s:nat | s <= 256} .<256-s>. (
    levels: !KindLevels,
    k: int(k),
    choices: !KindChoices,
    mask: ByteValue,
    state: int(s)
):<!wrt> void =
    if state < 256 then let
        val chosen = byte_and(state, mask)
        val used = byte_without(mask, bufn_get(choices, 256 + chosen))
        val () =
            bufn_set(levels, 256 * k + state, level_byte(state, bufn_get(choices, chosen), used))
    in
        kind_painted(levels, k, choices, mask, state + 1)
    end

(* The number of a level: 3, or Level3. One no layout has is as the last, which no key uses either. *)
fn level_word{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> intBtwe(1, KEY_LEVELS) = let
    val number = (
        if size > 5 then (
            if word_is(text, at, 5, "level") then
                word_number(text, at + 5, size - 5)
            else
                word_number(text, at, size)
        ) else
            word_number(text, at, size)
    ): NumberRead
in
    if number <= 0 then
        LEVEL_COUNT
    else if number <= LEVEL_COUNT then
        number
    else
        LEVEL_COUNT
end

(* Of two sets of modifiers that stand for the same real ones the first counts, and only what is said next to it
   of the modifiers it leaves: whether the last map statement was such a first one. *)
datatype MapSaid =
    | MapCounts
    | MapSpent

(* map[Shift] = 2; from after the word on: what a set of modifiers chooses. A set with a modifier no state holds
   is never chosen by. *)
fn chosen_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    choices: !KindChoices,
    mask: ByteValue
):<!wrt> MapSaid = let
    val open_ = token(text, i, e)
    val by = modifiers_read(virtuals, text, open_.next, e)
    val equal = mark_after(text, by.next, e, CHAR_EQUAL)
    val level = token(text, equal.next, e)
    val set = byte_and(by.held.real, mask)
in
    if by.held.beyond orelse bufn_get(choices, set) > 0 then
        MapSpent()
    else let
        val () = bufn_set(choices, set, level_word(text, level.at, level.size))
    in
        MapCounts()
    end
end

(* preserve[Lock] = Lock; the same way: what the set above it leaves. *)
fn kept_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    choices: !KindChoices,
    mask: ByteValue
):<!wrt> void = let
    val open_ = token(text, i, e)
    val by = modifiers_read(virtuals, text, open_.next, e)
    val equal = mark_after(text, by.next, e, CHAR_EQUAL)
    val kept = modifiers_read(virtuals, text, equal.next, e)
    val set = byte_and(by.held.real, mask)
in
    if not(by.held.beyond) then bufn_set(choices, 256 + set, kept.held.real)
end

(* The statements of a kind from i on. The modifiers it chooses by stand first; all of them together at the
   end. *)
fun kind_said{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    choices: !KindChoices,
    mask: ByteValue,
    said: MapSaid
):<!wrt> ByteValue =
    if i < e then let
        val word = token(text, i, e)
        val stop = mark_after(text, word.next, e, CHAR_SEMICOLON)
    in
        if word_is(text, word.at, word.size, "map") then let
            val more = chosen_read(text, word.next, stop.at, virtuals, choices, mask)
        in
            kind_said(text, stop.next, e, virtuals, choices, mask, more)
        end else if word_is(text, word.at, word.size, "preserve") then let
            val () = (
                case+ said of
                | MapCounts() => kept_read(text, word.next, stop.at, virtuals, choices, mask)
                | MapSpent() => ()
            )
        in
            kind_said(text, stop.next, e, virtuals, choices, mask, said)
        end else if word_is(text, word.at, word.size, "modifiers") then let
            val equal = token(text, word.next, stop.at)
            val by = modifiers_read(virtuals, text, equal.next, stop.at)
        in
            kind_said(text, stop.next, e, virtuals, choices, by.held.real, said)
        end else
            kind_said(text, stop.next, e, virtuals, choices, mask, said)
    end else
        mask

(* ---- The section ---- *)

(* Every kind from k on is as kind 0. *)
fun kinds_as_first{k:pos | k <= KEY_KINDS} .<KEY_KINDS-k>. (
    levels: !KindLevels,
    k: int(k)
):<!wrt> void =
    if k < KIND_COUNT then let
        val () = bufn_move(levels, 256 * k, 0, 256)
    in
        kinds_as_first(levels, k + 1)
    end

(* Whether a kind of the section was read before. *)
datatype KindsSeen =
    | NoKindSeen
    | SomeKindSeen

(* The levels said between i and e, for kind k and, when it is the section's first, for every kind until
   the section says more of it. *)
fn kind_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    choices: !KindChoices,
    levels: !KindLevels,
    k: KindRead,
    seen: KindsSeen
):<!wrt> void = let
    val () = choices_clear(choices, 0)
    val mask = kind_said(text, i, e, virtuals, choices, 0, MapCounts())
in
    case+ seen of
    | NoKindSeen() => let
            val () = kind_painted(levels, KIND_FIRST, choices, mask, 0)
        in
            kinds_as_first(levels, 1)
        end
    | SomeKindSeen() => if k >= 0 then kind_painted(levels, k, choices, mask, 0)
end

fun kinds_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    kinds: !KindNames(m),
    choices: !KindChoices,
    levels: !KindLevels,
    seen: KindsSeen
):<!wrt> void =
    if i < e then let
        val word = token(text, i, e)
    in
        if word_is(text, word.at, word.size, "type") then let
            val name = token(text, word.next, e)
            val open_ = mark_after(text, name.next, e, CHAR_LBRACE)
            val close = mark_after(text, open_.next, e, CHAR_RBRACE)
            val k = kind_known(kinds, text, name.at, name.size)
            val () = kind_read(text, open_.next, close.at, virtuals, choices, levels, k, seen)
        in
            kinds_from(text, close.next, e, virtuals, kinds, choices, levels, SomeKindSeen())
        end else if word_is(text, word.at, word.size, "virtual_modifiers") then let
            val next = virtual_declared(virtuals, text, word.next, e)
        in
            kinds_from(text, next, e, virtuals, kinds, choices, levels, seen)
        end else let
            val stop = mark_after(text, i, e, CHAR_SEMICOLON)
        in
            kinds_from(text, stop.next, e, virtuals, kinds, choices, levels, seen)
        end
    end

implement kinds_read(text, types, virtuals, kinds, levels) = let
    val choices = bufn_make(512)
    val () = choices_clear(choices, 0)
    val () = kind_painted(levels, KIND_FIRST, choices, 0, 0)
    val () = kinds_as_first(levels, 1)
    val () =
        kinds_from(text, types.from, types.upto, virtuals, kinds, choices, levels, NoKindSeen())
in
    bufn_free(choices)
end
