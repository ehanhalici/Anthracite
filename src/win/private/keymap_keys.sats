(* The keys of a keyboard map (xkb_symbols): the symbols of each, its kinds, and whether it repeats. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "win/keymap_state.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_names.sats"
staload "win/private/keymap_modifiers.sats"
staload "win/private/keymap_interprets.sats"
staload "win/private/keymap_kinds.sats"

datatype KeysRead =
    | KeysTold
    (* no key gives a symbol *)
    | KeysNone
    (* more keys, symbols or kinds of key than there is room for *)
    | KeysTooMany

(* The keys go into map; the virtual modifiers learn what they stand for from the keys that have them, and the
   kinds the keys use get their numbers. *)
fun keymap_keys_read
    {m:nat | m <= SZ_MAX}
    {n:nat | n <= INTERPRETS}
    {g,s:nat | g <= SZ_MAX; s <= SZ_MAX}
(
    text: !BufN(m),
    symbols: Section(m),
    modifiers: Section(m),
    names: !KeyNames(m),
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    kinds: !KindNames(m),
    map: !KeymapOf(g, s)
):<1> KeysRead
