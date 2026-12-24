(* The names a keyboard map gives its keys (xkb_keycodes): <AE01> = 10. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "win/keymap_state.sats"
staload "win/private/keymap_text.sats"
staload "win/private/keymap_index.sats"

(* A name is kept as where the text has it; the names are found by their hash. *)
stadef NAME_SLOTS = 2048

typedef KeyNameSlot(m:int) = [a,l:nat | a + l <= m] @{
    at = int(a),
    size = int(l),
    code = natLt(KEYMAP_KEYS)
}

vtypedef KeyNames(m:int) = [l:addr] arrayptr(KeyNameSlot(m), l, NAME_SLOTS)

fun key_names_make{m:nat | m <= SZ_MAX}():<1> KeyNames(m)
fun key_names_free{m:nat}(names: KeyNames(m)):<1> void

(* The names of the section and their other names (alias). A name whose code is beyond the keys is left out, and
   so is one that finds no place near its hash: only a text made for it has such. *)
fun key_names_read{m:nat | m <= SZ_MAX}(
    text: !BufN(m),
    keycodes: Section(m),
    names: !KeyNames(m)
):<!wrt> void

typedef KeyCodeFound = [c:int | ~1 <= c; c < KEYMAP_KEYS] int(c)

(* The code of the key a word is the name of, ~1 when it is no name or that of no key. *)
fun key_word_code{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    names: !KeyNames(m),
    text: !BufN(m),
    kind: TokenKind,
    at: int(a),
    size: int(l)
):<> KeyCodeFound
