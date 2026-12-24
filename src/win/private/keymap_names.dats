#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
#include "mem_array.hats"
staload "win/private/keymap_text.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_names.sats"

macdef NAME_SLOT_COUNT = 2048
macdef KEY_COUNT = 1024

(* How many places after its own a name is looked for at. *)
#define NAME_TRIES 64

(* A place without a name has the size 0. *)
implement key_names_make{m}() =
    mem_array_make_elt<KeyNameSlot(m)>(i2sz(NAME_SLOT_COUNT), @{at = 0, size = 0, code = 0})

implement key_names_free{m}(names) = mem_array_free<KeyNameSlot(m)>(names, i2sz(NAME_SLOT_COUNT))

(* ---- Places ---- *)

typedef NameSlot = natLt(NAME_SLOTS)

fun name_hash{m:nat | m <= SZ_MAX}{a,l,j:nat | a + l <= m; j <= l} .<l-j>. (
    text: !BufN(m),
    at: int(a),
    size: int(l),
    j: int(j),
    hash: natLt(65536)
):<> natLt(65536) =
    if j < size then
        name_hash(text, at, size, j + 1, (hash * 257 + bufn_get(text, at + j)) % 65536)
    else
        hash

(* Names that follow one another (<I121>, <I122>) get places far apart. *)
fn first_slot(hash: natLt(65536)):<> NameSlot = (hash * 1103) % NAME_SLOT_COUNT

(* The place that has the name, or the free one where it would be; ~1 when all that are tried have
   others. *)
fun slot_from{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}{t:nat} .<t>. (
    names: !KeyNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l),
    slot: NameSlot,
    tries: int(t)
):<> [r:int | ~1 <= r; r < NAME_SLOTS] int(r) =
    if tries > 0 then let
        val held = names[slot]
    in
        if held.size = 0 then
            slot
        else if words_same(text, held.at, held.size, at, size) then
            slot
        else
            slot_from(names, text, at, size, (slot + 1) % NAME_SLOT_COUNT, tries - 1)
    end else
        ~1

fn slot_of{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    names: !KeyNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> [r:int | ~1 <= r; r < NAME_SLOTS] int(r) =
    if size > 0 then
        slot_from(names, text, at, size, first_slot(name_hash(text, at, size, 0, 0)), NAME_TRIES)
    else
        ~1

(* The code of the key of that name, ~1 when there is none. *)
fn key_name_code{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    names: !KeyNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> KeyCodeFound = let
    val slot = slot_of(names, text, at, size)
in
    if slot < 0 then
        ~1
    else let
        val held = names[slot]
    in
        if held.size = 0 then ~1 else held.code
    end
end

fn key_name_put{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    names: !KeyNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l),
    code: KeyCodeFound
):<!wrt> void =
    if code >= 0 then let
        val slot = slot_of(names, text, at, size)
    in
        if slot >= 0 then names[slot] := @{at = at, size = size, code = code}
    end

(* ---- The section ---- *)

(* The code a word is, ~1 when it is none or beyond the keys. *)
fn code_word{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    kind: TokenKind,
    at: int(a),
    size: int(l)
):<> KeyCodeFound =
    case+ kind of
    | TokenWord() => let
            val code = word_number(text, at, size)
        in
            if code < KEY_COUNT then code else ~1
        end
    | TokenKey() => ~1
    | TokenText() => ~1
    | TokenMark() => ~1
    | TokenEnd() => ~1
    | TokenBroken() => ~1

implement key_word_code(names, text, kind, at, size) =
    case+ kind of
    | TokenKey() => key_name_code(names, text, at, size)
    | TokenWord() => ~1
    | TokenText() => ~1
    | TokenMark() => ~1
    | TokenEnd() => ~1
    | TokenBroken() => ~1

(* A key's name begins the statement that gives it a code, or stands first after alias; every other word of the
   section is passed over. *)
fun names_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m)
):<!wrt> void =
    if i < e then let
        val name = token(text, i, e)
    in
        case+ name.kind of
        | TokenKey() => let
                val equal = token(text, name.next, e)
                val value = token(text, equal.next, e)
            in
                if equal.mark = CHAR_EQUAL then let
                    val code = code_word(text, value.kind, value.at, value.size)
                    val known = key_word_code(names, text, value.kind, value.at, value.size)
                    val () = key_name_put(
                        names,
                        text,
                        name.at,
                        name.size,
                        (if code < 0 then known else code)
                    )
                in
                    names_from(text, value.next, e, names)
                end else
                    names_from(text, name.next, e, names)
            end
        | TokenWord() => names_from(text, name.next, e, names)
        | TokenText() => names_from(text, name.next, e, names)
        | TokenMark() => names_from(text, name.next, e, names)
        | TokenEnd() => ()
        | TokenBroken() => ()
    end

implement key_names_read(text, keycodes, names) =
    names_from(text, keycodes.from, keycodes.upto, names)
