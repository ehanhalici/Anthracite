#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/keymap_us.hats"

staload "mem.sats"
staload "win/key_symbol.sats"
staload "win/keymap_state.sats"
staload "win/keymap.sats"
staload "win/private/symbol_tables.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_names.sats"
staload "win/private/keymap_modifiers.sats"
staload "win/private/keymap_interprets.sats"
staload "win/private/keymap_kinds.sats"
staload "win/private/keymap_keys.sats"
#include "mem_array.hats"

macdef KEY_COUNT = 1024

(* The longest text a map can have. Those of the common layouts are 35 to 75 KB. *)
macdef TEXT_MAX = 1048576

(* ---- Room ---- *)

fn key_unknown{g:nat}():<> KeyRow(g) =
    @{first = 0, count = 0, beyond = BEYOND_WRAPS, repeats = false}

fn keymap_make{g,s:nat | g <= SZ_MAX; s <= SZ_MAX}(g: int(g), s: int(s)):<1> KeymapOf(g, s) =
    KEYMAP(
        mem_array_make_elt<KeyRow(g)>(i2sz(KEY_COUNT), key_unknown{g}()),
        mem_array_make_elt<KeyLayout(s)>(i2sz(g), @{kind = 0, first = 0, width = 0}),
        mem_array_make_elt<KeySymbol>(i2sz(s), 0),
        bufn_make(256 * 64),
        1,
        g,
        s
    )

fn keymap_dispose{g,s:nat}(map: KeymapOf(g, s)):<1> void = let
    val+ ~KEYMAP(rows, layouts, symbols, levels, _, g, s) = map
    val () = mem_array_free<KeyRow(g)>(rows, i2sz(KEY_COUNT))
    val () = mem_array_free<KeyLayout(s)>(layouts, i2sz(g))
    val () = mem_array_free<KeySymbol>(symbols, i2sz(s))
in
    bufn_free(levels)
end

implement keymap_free(map) = keymap_dispose(map)

(* ---- Reading ---- *)

(* The most layouts a key has among those from c on, and among those before it, most. *)
fun layouts_most{g:nat}{l:addr}{c:nat | c <= KEYMAP_KEYS} .<KEYMAP_KEYS-c>. (
    rows: !arrayptr(KeyRow(g), l, KEYMAP_KEYS),
    c: int(c),
    most: intBtwe(1, KEY_LAYOUTS)
):<> intBtwe(1, KEY_LAYOUTS) =
    if c < KEY_COUNT then let
        val row = rows[c]
        val count = row.count
        val more = (if count > most then count else most): intBtwe(1, KEY_LAYOUTS)
    in
        layouts_most{g}(rows, c + 1, more)
    end else
        most

(* The parts of the text, in the order they need one another: the names of the keys, what symbols are interpreted
   as, the keys with the modifiers they have, and last the kinds the keys use. *)
fn parts_read{m:nat | m <= SZ_MAX}{n:nat | n <= m}{g,s:nat | g <= SZ_MAX; s <= SZ_MAX}(
    text: !BufN(m),
    index: &KeymapIndex(n),
    map: !KeymapOf(g, s)
):<1> KeysRead = let
    val names = key_names_make{m}()
    val () = key_names_read(text, index.keycodes, names)
    val virtuals = virtual_make{m}()
    val interprets = interprets_make()
    val count = interprets_read(text, index.compat, virtuals, interprets)
    val kinds = kind_names_make{m}()
    val told = keymap_keys_read{m}{..}{g,s}(
        text,
        index.symbols,
        index.modifiers,
        names,
        virtuals,
        interprets,
        count,
        kinds,
        map
    )
    val+ KEYMAP(_, _, _, levels, _, _, _) = map
    val () = kinds_read(text, index.types, virtuals, kinds, levels)
    val () = kind_names_free{m}(kinds)
    val () = interprets_free(interprets)
    val () = virtual_free{m}(virtuals)
    val () = key_names_free{m}(names)
in
    if count >= 256 then KeysTooMany() else told
end

fn keymap_done{g,s:nat | g <= SZ_MAX; s <= SZ_MAX}(
    map: KeymapOf(g, s),
    read: KeysRead
):<1> KeymapRead =
    case+ read of
    | KeysTold() => let
            val+ @KEYMAP(rows, _, _, _, most, _, _) = map
            val () = most := layouts_most{g}(rows, 0, 1)
            prval () = fold@(map)
        in
            KeymapReady(map)
        end
    | KeysNone() => let
            val () = keymap_dispose(map)
        in
            KeymapRefused(KeymapWithoutKeys())
        end
    | KeysTooMany() => let
            val () = keymap_dispose(map)
        in
            KeymapRefused(KeymapTooLong())
        end

implement keymap_read{m,n}(text, n) = let
    val _ (* its bound is what is asked *) = bufn_capacity(text)
in
    if n > TEXT_MAX then
        KeymapRefused(KeymapTooLong())
    else let
        var index: KeymapIndex(n) = keymap_index_none{n}()
    in
        case+ keymap_index(text, n, index) of
        | KeymapBroken() => KeymapRefused(KeymapMalformed())
        | KeymapWhole() => let
                (* the last layout of a key has a list: its brackets, and those of its number or the lists of
                   the layouts before it, so no key has more layouts than twice its brackets *)
                val map = keymap_make(2 * index.lists, index.lists + index.commas)
                val read = parts_read{m}{n}(text, index, map)
            in
                keymap_done(map, read)
            end
    end
end

implement keymap_us() = let
    var text: Buf = buf_make(8192)
    val () = buf_push_cstr(text, keymap_us_text())
    val [m:int] bytes = buf_index_open(text)
    val n = bufn_len(bytes)
    val read = keymap_read(bytes, n)
    val () = bufn_free(bytes)
in
    case+ read of
    | ~KeymapReady(map) => map
    (* the text above is a whole map: tests/win/keymap_contracts.dats *)
    | ~KeymapRefused(_) => keymap_make(0, 0)
end

(* ---- Keys ---- *)

(* The layout of a key with count of them that a number stands for; ~1 when it has none. most: the layouts of the
   map, beyond which the numbers go around for every key alike. *)
fn layout_chosen{c:nat | c <= KEY_LAYOUTS}(
    count: int(c),
    most: intBtwe(1, KEY_LAYOUTS),
    beyond: LayoutBeyond,
    layout: Nat
):<> [r:int | ~1 <= r; r < c] int(r) = let
    val told = (if layout < most then layout else layout % most): Nat
in
    if count = 0 then
        ~1
    else if told < count then
        told
    else if beyond = BEYOND_WRAPS then
        told % count
    else if beyond < BEYOND_LAYOUT then
        count - 1
    else if beyond - BEYOND_LAYOUT < count then
        beyond - BEYOND_LAYOUT
    else
        0
end

implement keymap_symbol(map, key, state, layout) = let
    val+ KEYMAP(rows, layouts, symbols, levels, most, _, _) = map
    val row = rows[key]
    val first = row.first
    val i = layout_chosen(row.count, most, row.beyond, layout)
in
    if i < 0 then
        0
    else let
        val chosen = layouts[first + i]
        val cell = bufn_get(levels, 256 * chosen.kind + state)
        val level = cell % 64
        val start = chosen.first
        val width = chosen.width
        val symbol = (
            if level < width then
                symbols[start + level]
            else
                0
        ): KeySymbol
    in
        if cell >= 64 then
            symbol_upper(symbol)
        else
            symbol
    end
end

implement keymap_repeats(map, key) = let
    val+ KEYMAP(rows, _, _, _, _, _, _) = map
    val row = rows[key]
in
    row.repeats
end
