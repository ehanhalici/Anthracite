(* The kinds of key a keyboard map has (xkb_types), and which level each has under each state of the
   modifiers. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "win/key_symbol.sats"
staload "win/keymap_state.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_modifiers.sats"

(* The names of the kinds the keys of a map use, as where the text has them. Kind 0 is the map's first and those
   of keys that name none (kind_found) come next, so these have a number before the text is read. *)
typedef KindSlot(m:int) = [a,l:nat | a + l <= m] @{
    at = int(a),
    size = int(l)
}

vtypedef KindNames(m:int) = [l:addr] arrayptr(KindSlot(m), l, KEY_KINDS)

fun kind_names_make{m:nat | m <= SZ_MAX}():<1> KindNames(m)
fun kind_names_free{m:nat}(kinds: KindNames(m)):<1> void

(* The kind of that name, which has a number from now on; ~1 when no number is left. *)
fun kind_named{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    kinds: !KindNames(m),
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<!wrt> [k:int | ~1 <= k; k < KEY_KINDS] int(k)

(* The kind of a layout whose map names none, from its first four symbols (0 after its last) and how many levels
   it has: a number pad's key, a letter's, or another's. *)
fun kind_found(
    s1: KeySymbol,
    s2: KeySymbol,
    s3: KeySymbol,
    s4: KeySymbol,
    width: natLte(KEY_LEVELS)
):<> KeyKind

(* The levels of every kind that has a number, from the section; one the section does not have is as its first
   is, or has one level when there is none. *)
fun kinds_read{m:nat | m <= SZ_MAX}(
    text: !BufN(m),
    types: Section(m),
    virtuals: !VirtualModifiers(m),
    kinds: !KindNames(m),
    levels: !KindLevels
):<1> void
