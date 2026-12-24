(* The parts of a keyboard map's text, found before any of them is read: a text that breaks off, or opens a
   bracket, a key's name or a quotation it does not close, is told here. *)
staload "mem.sats"
staload "foundation/arith.sats"

(* What is between the braces of a section; empty for a section the map does not have. *)
typedef Section(m:int) = [a,b:nat | a <= b; b <= m] @{
    from = int(a),
    upto = int(b)
}

typedef KeymapIndex(m:int) = @{
    keycodes = Section(m),
    types = Section(m),
    compat = Section(m),
    symbols = Section(m),
    (* the end of the symbols from their first modifier_map statement on: they stand after the keys, and what
       the keys mean needs them *)
    modifiers = Section(m),
    (* how many [ and how many commas the symbols have: no more lists, and no more symbols *)
    lists = natLte(m),
    commas = natLte(m)
}

datatype KeymapShape =
    | KeymapWhole
    | KeymapBroken

fun keymap_index_none{m:nat}():<> KeymapIndex(m)

fun keymap_index{m,n:nat | n <= m; m <= SZ_MAX}(
    text: !BufN(m),
    n: int(n),
    index: &KeymapIndex(n) >> _
):<!wrt> KeymapShape
