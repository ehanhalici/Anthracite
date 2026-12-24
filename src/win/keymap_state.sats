(* What a keyboard's map holds once its text is read (win/keymap.sats): of each key its layouts, of each
   layout its symbols, one a level, and of each kind of key which modifiers choose which level. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "win/key_symbol.sats"

(* The keys of a map (KEY_CODES of win/keymap.sats), the layouts one key has at most (the format's own
   limit), and the levels of a layout (that of X's key types). *)
stadef KEYMAP_KEYS = 1024
stadef KEY_LAYOUTS = 4
stadef KEY_LEVELS = 64

(* The kinds of key (the types of xkb): how a state of the modifiers chooses the level. A map of the common
   layouts has about fifteen in use. Kind 0 is the map's first, which stands for one it does not have. *)
stadef KEY_KINDS = 64
typedef KeyKind = natLt(KEY_KINDS)

(* For each kind and state one byte: the level, and 64 more when Lock is on and the kind has no use for it, so that
   the symbol is typed as its capital. *)
stadef KIND_BYTES = 256 * KEY_KINDS
vtypedef KindLevels = BufN(KIND_BYTES)

(* One layout of a key: its kind, and its symbols, the width of them from first on. *)
typedef KeyLayout(s:int) = [f,w:nat | f + w <= s] @{
    kind = KeyKind,
    first = int(f),
    width = int(w)
}

(* Which layout stands for a number beyond the layouts of a key: the numbers go around, the last one, or the
   layout of number n (BEYOND_LAYOUT + n). *)
typedef LayoutBeyond = natLt(6)

macdef BEYOND_WRAPS = 0
macdef BEYOND_LAST = 1
macdef BEYOND_LAYOUT = 2

(* A key: its layouts, count of them from first on. *)
typedef KeyRow(g:int) = [f,c:nat | f + c <= g; c <= KEY_LAYOUTS] @{
    first = int(f),
    count = int(c),
    beyond = LayoutBeyond,
    repeats = bool
}

(* Room for g layouts and s symbols, found from the text before it is read; after the tables, the most layouts a key
   of the map has. *)
datavtype KeymapOf(g:int,s:int) =
    {lk,lg,ls:addr} KEYMAP(g, s) of (
        arrayptr(KeyRow(g), lk, KEYMAP_KEYS),
        arrayptr(KeyLayout(s), lg, g),
        arrayptr(KeySymbol, ls, s),
        KindLevels,
        intBtwe(1, KEY_LAYOUTS),
        int(g),
        int(s)
    )

vtypedef KeymapState = [g,s:nat | g <= SZ_MAX; s <= SZ_MAX] KeymapOf(g, s)
