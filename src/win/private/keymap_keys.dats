#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "win/private/byte_bits.hats"

staload "mem.sats"
staload "win/key_symbol.sats"
staload "win/keymap_state.sats"
staload "win/private/keymap_text.sats"
staload "win/private/symbol_names.sats"
staload "win/private/keymap_index.sats"
staload "win/private/keymap_names.sats"
staload "win/private/keymap_modifiers.sats"
staload "win/private/keymap_interprets.sats"
staload "win/private/keymap_kinds.sats"
staload "win/private/keymap_keys.sats"
#include "mem_array.hats"

macdef KEY_COUNT = 1024
macdef LAYOUT_COUNT = 4
macdef LEVEL_COUNT = 64

(* While a key is read: a symbol whose name the program does not know. It is more than none to the kind and the
   interpretation of the key, and none once the key is kept. *)
macdef NAMELESS = 0x20000000

(* ---- The real modifiers of the keys ---- *)

(* For each key's code a byte. *)
vtypedef KeyModifiers = BufN(KEYMAP_KEYS)

fun key_modifiers_clear{c:nat | c <= KEYMAP_KEYS} .<KEYMAP_KEYS-c>. (
    held: !KeyModifiers,
    c: int(c)
):<!wrt> void =
    if c < KEY_COUNT then let
        val () = bufn_set(held, c, 0)
    in
        key_modifiers_clear(held, c + 1)
    end

(* The keys named between i and e have the modifiers too. *)
fun keys_hold{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m),
    held: !KeyModifiers,
    mods: ByteValue
):<!wrt> void =
    if i < e then let
        val word = token(text, i, e)
        val code = key_word_code(names, text, word.kind, word.at, word.size)
        val () = if code >= 0 then bufn_set(held, code, byte_or(bufn_get(held, code), mods))
    in
        keys_hold(text, word.next, e, names, held, mods)
    end

(* The statement modifier_map Shift { <LFSH>, <RTSH> } whose first word is at i. *)
fn modifier_map_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m),
    virtuals: !VirtualModifiers(m),
    held: !KeyModifiers
):<!wrt> void = let
    val word = token(text, i, e)
    val mods = modifiers_read(virtuals, text, word.next, e)
in
    if word_is(text, word.at, word.size, "modifier_map") then
        keys_hold(text, mods.next, e, names, held, mods.held.real)
end

fun key_modifiers_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m),
    virtuals: !VirtualModifiers(m),
    held: !KeyModifiers
):<!wrt> void =
    if i < e then let
        val stop = mark_after(text, i, e, CHAR_SEMICOLON)
        val () = modifier_map_read(text, i, stop.at, names, virtuals, held)
    in
        key_modifiers_from(text, stop.next, e, names, virtuals, held)
    end

(* ---- What a key says ---- *)

typedef KindRead = [k:int | ~1 <= k; k < KEY_KINDS] int(k)

(* A layout of a key while the key is read: its symbols, once their list is given, its kind when the map names
   it (~1 when not), and whether the map says what its levels do, so that they are not interpreted: actions are the
   levels up to the last that does something. *)
typedef LayoutDraft(s:int) = [f,w,a:nat | f + w <= s; w <= KEY_LEVELS; a <= KEY_LEVELS] @{
    first = int(f),
    width = int(w),
    given = bool,
    kind = KindRead,
    acts = bool,
    actions = int(a)
}

vtypedef KeyDrafts(s:int) = [l:addr] arrayptr(LayoutDraft(s), l, KEY_LAYOUTS)

datatype RepeatSaid =
    | RepeatUnsaid
    | RepeatYes
    | RepeatNo

(* What holds for the whole key: the kind of the layouts that name none, and whether the map names its virtual
   modifiers. fits: there was room for all of it. *)
typedef KeySaid = @{
    kind = KindRead,
    repeats = RepeatSaid,
    beyond = LayoutBeyond,
    named = bool,
    fits = bool
}

fn draft_none{s:nat}():<> LayoutDraft(s) =
    @{first = 0, width = 0, given = false, kind = ~1, acts = false, actions = 0}

fn key_begun{s:nat}(drafts: !KeyDrafts(s)):<!wrt> KeySaid = let
    val () = drafts[0] := draft_none{s}()
    val () = drafts[1] := draft_none{s}()
    val () = drafts[2] := draft_none{s}()
    val () = drafts[3] := draft_none{s}()
in
    @{kind = ~1, repeats = RepeatUnsaid(), beyond = BEYOND_WRAPS, named = false, fits = true}
end

(* ---- The symbols of a layout ---- *)

fn symbol_word{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> KeySymbol =
    if word_is(text, at, size, "nosymbol") then
        0
    else let
        val symbol = symbol_named(text, at, size)
    in
        if symbol < 0 then NAMELESS else symbol
    end

(* A level has one symbol, or several between braces: the first of them counts. *)
datatype LevelPart =
    | SymbolAlone
    | SymbolAmong

(* The symbol of the level at i, and the place of the comma or the bracket after it. *)
typedef LevelRead(i:int,e:int) = [x:nat | i <= x; x <= e] @{
    symbol = KeySymbol,
    next = int(x)
}

fun level_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    part: LevelPart,
    symbol: KeySymbol
):<> LevelRead(i, e) =
    if i < e then let
        val word = token(text, i, e)
    in
        case+ word.kind of
        | TokenWord() => let
                val read = (
                    if symbol = 0 then
                        symbol_word(text, word.at, word.size)
                    else
                        symbol
                ): KeySymbol
            in
                level_read(text, word.next, e, part, read)
            end
        | TokenMark() =>
            if word.mark = CHAR_LBRACE then
                level_read(text, word.next, e, SymbolAmong(), symbol)
            else if word.mark = CHAR_RBRACE then
                level_read(text, word.next, e, SymbolAlone(), symbol)
            else if word.mark = CHAR_RBRACKET then
                @{symbol = symbol, next = i}
            else if word.mark = CHAR_COMMA then (
                case+ part of
                | SymbolAlone() => @{symbol = symbol, next = i}
                | SymbolAmong() => level_read(text, word.next, e, part, symbol)
            ) else
                level_read(text, word.next, e, part, symbol)
        | TokenKey() => level_read(text, word.next, e, part, symbol)
        | TokenText() => level_read(text, word.next, e, part, symbol)
        | TokenEnd() => @{symbol = symbol, next = e}
        | TokenBroken() => @{symbol = symbol, next = e}
    end else
        @{symbol = symbol, next = i}

(* The width symbols kept from first on, whether all of the list found room, and the place after its
   bracket. *)
typedef ListRead(i:int,e:int,f:int,s:int) = [x,w:nat |
    i <= x;
    x <= e;
    f + w <= s;
    w <= KEY_LEVELS
] @{
    width = int(w),
    fits = bool,
    next = int(x)
}

fun levels_read
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i:nat | i <= e}
    {g,s,f,w:nat | f + w <= s; w <= KEY_LEVELS; s <= SZ_MAX}
    .<e-i>.
(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    map: !KeymapOf(g, s),
    first: int(f),
    width: int(w)
):<!wrt> ListRead(i, e, f, s) = let
    val level = level_read(text, i, e, SymbolAlone(), 0)
    val mark = token(text, level.next, e)
    val+ KEYMAP(_, _, symbols, _, _, _, room) = map
in
    if width >= LEVEL_COUNT then let
        val stop = mark_after(text, i, e, CHAR_RBRACKET)
    in
        @{width = width, fits = true, next = stop.next}
    end else if first + width >= room then
        @{width = width, fits = false, next = e}
    else let
        val () = symbols[first + width] := level.symbol
    in
        if mark.mark = CHAR_COMMA then (
            if i < e then
                levels_read(text, mark.next, e, map, first, width + 1)
            else
                @{width = width + 1, fits = true, next = i}
        ) else
            @{width = width + 1, fits = true, next = mark.next}
    end
end

(* ---- The statements of a key ---- *)

(* A layout of a key by its number: 1, or Group1; ~1 when a key can have none of that number. *)
typedef LayoutRead = [g:int | ~1 <= g; g < KEY_LAYOUTS] int(g)

fn layout_word{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> LayoutRead = let
    val number = (
        if size > 5 then (
            if word_is(text, at, 5, "group") then
                word_number(text, at + 5, size - 5)
            else
                word_number(text, at, size)
        ) else
            word_number(text, at, size)
    ): NumberRead
in
    if number <= 0 then
        ~1
    else if number <= LAYOUT_COUNT then
        number - 1
    else
        ~1
end

(* What a statement of a key is about: the layout in brackets after its word (~1 when there is none), and the place
   after the = that follows, or after the word when none does. *)
typedef Subject(i:int,e:int) = [x:nat | i <= x; x <= e] @{
    layout = LayoutRead,
    next = int(x)
}

fn subject_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> Subject(i, e) = let
    val mark = token(text, i, e)
in
    if mark.mark = CHAR_LBRACKET then let
        val number = token(text, mark.next, e)
        val close = token(text, number.next, e)
        val equal = token(text, close.next, e)
    in
        @{layout = layout_word(text, number.at, number.size), next = equal.next}
    end else if mark.mark = CHAR_EQUAL then
        @{layout = ~1, next = mark.next}
    else
        @{layout = ~1, next = i}
end

(* What a key has for each of its layouts: a list of symbols, and one of actions. *)
datatype ListKind =
    | SymbolList
    | ActionList

(* Of which kind the list is whose bracket ends at i: the first word of a list of actions is called. *)
fn list_kind{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> ListKind = let
    val word = token(text, i, e)
    val inner = token(text, word.next, e)
    val after = token(text, inner.next, e)
    val called = (
        if word.mark = CHAR_LBRACE then
            after.mark
        else
            inner.mark
    ): ByteValue
in
    if called = CHAR_LPAREN then
        ActionList()
    else
        SymbolList()
end

(* The layout a list without a number is for: the first that has none of its kind, from layout k on; ~1 when all
   have. *)
fun layout_open{s:nat}{k:nat | k <= KEY_LAYOUTS} .<KEY_LAYOUTS-k>. (
    drafts: !KeyDrafts(s),
    kind: ListKind,
    k: int(k)
):<> LayoutRead =
    if k < LAYOUT_COUNT then let
        val draft = drafts[k]
        val taken = (
            case+ kind of
            | SymbolList() => draft.given
            | ActionList() => draft.acts
        ): bool
    in
        if taken then
            layout_open{s}(drafts, kind, k + 1)
        else
            k
    end else
        ~1

(* The list whose bracket ends at i is the symbols of the layout, kept from used on. The place after it. *)
fn symbols_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}{g,s:nat | s <= SZ_MAX}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    map: !KeymapOf(g, s),
    used: &natLte(s) >> _,
    drafts: !KeyDrafts(s),
    said: &KeySaid >> _,
    layout: LayoutRead
):<!wrt> [x:nat | i <= x; x <= e] int(x) =
    if layout < 0 then let
        val stop = mark_after(text, i, e, CHAR_RBRACKET)
    in
        stop.next
    end else let
        val draft = drafts[layout]
        val first = used
        val list = levels_read(text, i, e, map, first, 0)
        val () = used := first + list.width
        val () = drafts[layout] := @{
            first = first,
            width = list.width,
            given = true,
            kind = draft.kind,
            acts = draft.acts,
            actions = draft.actions
        }
        val () = if not(list.fits) then said.fits := false
    in
        list.next
    end

(* Whether what lies between i and e is an action, and not the one that does nothing; of several between braces the
   first word tells. *)
fn is_doing{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> bool = let
    val word = token(text, i, e)
in
    if word.mark = CHAR_LBRACE then let
        val inner = token(text, word.next, e)
    in
        inner.size > 0 andalso not(word_is(text, inner.at, inner.size, "noaction"))
    end else
        word.size > 0 andalso not(word_is(text, word.at, word.size, "noaction"))
end

(* The levels up to the last with an action, of a list of them between i and e; k are before i, and width is the
   answer for those. *)
fun actions_width
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i:nat | i <= e}
    {k,w:nat | w <= k; k <= KEY_LEVELS}
    .<e-i>.
(text: !BufN(m), i: int(i), e: int(e), k: int(k), width: int(w)):<> natLte(KEY_LEVELS) =
    if i >= e then
        width
    else if k >= LEVEL_COUNT then
        width
    else let
        val stop = mark_after(text, i, e, CHAR_COMMA)
    in
        if is_doing(text, i, stop.at) then
            actions_width(text, stop.next, e, k + 1, k + 1)
        else
            actions_width(text, stop.next, e, k + 1, width)
    end

(* The list of actions after its bracket at i is the layout's. The place after it. *)
fn actions_read{s:nat}{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    drafts: !KeyDrafts(s),
    layout: LayoutRead
):<!wrt> [x:nat | i <= x; x <= e] int(x) = let
    val stop = mark_after(text, i, e, CHAR_RBRACKET)
    val actions = actions_width(text, i, stop.at, 0, 0)
in
    if layout < 0 then
        stop.next
    else let
        val draft = drafts[layout]
        val () = drafts[layout] := @{
            first = draft.first,
            width = draft.width,
            given = draft.given,
            kind = draft.kind,
            acts = true,
            actions = actions
        }
    in
        stop.next
    end
end

(* The list whose bracket ends at i, for the layout, or, when that is ~1, for the next without one. *)
fn list_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}{g,s:nat | s <= SZ_MAX}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    map: !KeymapOf(g, s),
    used: &natLte(s) >> _,
    drafts: !KeyDrafts(s),
    said: &KeySaid >> _,
    kind: ListKind,
    layout: LayoutRead
):<!wrt> [x:nat | i <= x; x <= e] int(x) = let
    val next = layout_open{s}(drafts, kind, 0)
    val for_ = (if layout < 0 then next else layout): LayoutRead
in
    case+ kind of
    | SymbolList() => symbols_read(text, i, e, map, used, drafts, said, for_)
    | ActionList() => actions_read{s}(text, i, e, drafts, for_)
end

(* The same for a list with a name, symbols[Group1]= [ ... ], from after the name on. *)
fn named_list_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}{g,s:nat | s <= SZ_MAX}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    map: !KeymapOf(g, s),
    used: &natLte(s) >> _,
    drafts: !KeyDrafts(s),
    said: &KeySaid >> _,
    kind: ListKind
):<!wrt> [x:nat | i <= x; x <= e] int(x) = let
    val subject = subject_read(text, i, e)
    val open_ = token(text, subject.next, e)
in
    list_read(text, open_.next, e, map, used, drafts, said, kind, subject.layout)
end

(* The kind of one layout, or of all that name none. *)
fn kind_said{s:nat}{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l),
    kinds: !KindNames(m),
    drafts: !KeyDrafts(s),
    said: &KeySaid >> _,
    layout: LayoutRead
):<!wrt> void = let
    val kind = kind_named(kinds, text, at, size)
    val () = if kind < 0 then said.fits := false
in
    if layout < 0 then
        said.kind := kind
    else let
        val draft = drafts[layout]
    in
        drafts[layout] := @{
            first = draft.first,
            width = draft.width,
            given = draft.given,
            kind = kind,
            acts = draft.acts,
            actions = draft.actions
        }
    end
end

(* The virtual modifiers named between i and e stand for the key's real ones. *)
fun virtuals_said{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    mods: ByteValue
):<!wrt> void =
    if i < e then let
        val word = token(text, i, e)
    in
        case+ word.kind of
        | TokenWord() => let
                val v = virtual_named(virtuals, text, word.at, word.size)
                val () = virtual_stands{m}(virtuals, v, @{real = mods, beyond = false})
            in
                virtuals_said(text, word.next, e, virtuals, mods)
            end
        | TokenKey() => virtuals_said(text, word.next, e, virtuals, mods)
        | TokenText() => virtuals_said(text, word.next, e, virtuals, mods)
        | TokenMark() => virtuals_said(text, word.next, e, virtuals, mods)
        | TokenEnd() => ()
        | TokenBroken() => ()
    end

(* A statement about the whole key that is one word: whether it repeats, or what a number beyond its layouts
   means. *)
fn key_said{m:nat | m <= SZ_MAX}{a,l,b,k:nat | a + l <= m; b + k <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l),
    value: int(b),
    value_size: int(k),
    said: &KeySaid >> _
):<!wrt> void =
    if word_is(text, at, size, "repeat")
        orelse word_is(text, at, size, "repeats")
        orelse word_is(text, at, size, "repeating")
    then
        said.repeats := (
            if word_is_yes(text, value, value_size) then
                RepeatYes()
            else if word_is(text, value, value_size, "default") then
                RepeatUnsaid()
            else
                RepeatNo()
        )
    else if word_is(text, at, size, "groupsclamp") orelse word_is(text, at, size, "clampgroups")
    then
        said.beyond := BEYOND_LAST
    else if word_is(text, at, size, "groupsredirect")
        orelse word_is(text, at, size, "redirectgroups")
    then let
        val layout = layout_word(text, value, value_size)
    in
        if layout >= 0 then said.beyond := BEYOND_LAYOUT + layout
    end

fn is_virtuals{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> bool =
    word_is(text, at, size, "virtualmods")
        orelse word_is(text, at, size, "vmods")
        orelse word_is(text, at, size, "virtualmodifiers")

(* A statement that begins with a word, up to the comma that ends it: field, and value the place after what
   it is about. *)
fn field_read{s:nat}{m,e:nat | e <= m; m <= SZ_MAX}{a,l,x:nat | a + l <= m; x <= e}(
    text: !BufN(m),
    at: int(a),
    size: int(l),
    from: int(x),
    e: int(e),
    layout: LayoutRead,
    virtuals: !VirtualModifiers(m),
    kinds: !KindNames(m),
    drafts: !KeyDrafts(s),
    mods: ByteValue,
    said: &KeySaid >> _
):<!wrt> void = let
    val value = token(text, from, e)
in
    if word_is(text, at, size, "type") then
        kind_said{s}(text, value.at, value.size, kinds, drafts, said, layout)
    else if is_virtuals(text, at, size) then let
        val () = said.named := true
    in
        if mods > 0 then virtuals_said(text, from, e, virtuals, mods)
    end else
        key_said(text, at, size, value.at, value.size, said)
end

(* The statement of a key whose first word is at i, and the place after it. *)
fn statement_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i < e}{g,s:nat | s <= SZ_MAX}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    kinds: !KindNames(m),
    map: !KeymapOf(g, s),
    used: &natLte(s) >> _,
    drafts: !KeyDrafts(s),
    mods: ByteValue,
    said: &KeySaid >> _
):<!wrt> [x:nat | i < x; x <= e] int(x) = let
    val word = token(text, i, e)
in
    if word.mark = CHAR_COMMA then
        word.next
    else if word.mark = CHAR_LBRACKET then let
        val kind = list_kind(text, word.next, e)
    in
        list_read(text, word.next, e, map, used, drafts, said, kind, ~1)
    end else if word_is(text, word.at, word.size, "symbols") then
        named_list_read(text, word.next, e, map, used, drafts, said, SymbolList())
    else if word_is(text, word.at, word.size, "actions") then
        named_list_read(text, word.next, e, map, used, drafts, said, ActionList())
    else let
        val subject = subject_read(text, word.next, e)
        val stop = mark_after(text, word.next, e, CHAR_COMMA)
        val () = (
            if subject.next <= stop.at then
                field_read{s}(
                    text,
                    word.at,
                    word.size,
                    subject.next,
                    stop.at,
                    subject.layout,
                    virtuals,
                    kinds,
                    drafts,
                    mods,
                    said
                )
        )
    in
        stop.next
    end
end

fun statements_read{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}{g,s:nat | s <= SZ_MAX} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    virtuals: !VirtualModifiers(m),
    kinds: !KindNames(m),
    map: !KeymapOf(g, s),
    used: &natLte(s) >> _,
    drafts: !KeyDrafts(s),
    mods: ByteValue,
    said: &KeySaid >> _
):<!wrt> void =
    if i < e then let
        val next = statement_read(text, i, e, virtuals, kinds, map, used, drafts, mods, said)
    in
        statements_read(text, next, e, virtuals, kinds, map, used, drafts, mods, said)
    end

(* ---- A key that is read ---- *)

(* How many levels are left of w when those after the last symbol are not counted. *)
fun width_filled{ls:addr}{s,f,w:nat | f + w <= s; s <= SZ_MAX} .<w>. (
    symbols: !arrayptr(KeySymbol, ls, s),
    first: int(f),
    width: int(w)
):<> [r:nat | r <= w] int(r) =
    if width > 0 then (
        if symbols[first + width - 1] = 0 then
            width_filled(symbols, first, width - 1)
        else
            width
    ) else
        0

fn symbol_at{ls:addr}{s,f,w,k:nat | f + w <= s; s <= SZ_MAX}(
    symbols: !arrayptr(KeySymbol, ls, s),
    first: int(f),
    width: int(w),
    k: int(k)
):<> KeySymbol = if k < width then symbols[first + k] else 0

fn draft_kind{g,s:nat | s <= SZ_MAX}(
    map: !KeymapOf(g, s),
    draft: LayoutDraft(s),
    said: KindRead
):<> KeyKind = let
    val kind = draft.kind
in
    if kind >= 0 then
        kind
    else if said >= 0 then
        said
    else let
        val+ KEYMAP(_, _, symbols, _, _, _, _) = map
        val first = draft.first
        val filled = width_filled(symbols, first, draft.width)
        val actions = draft.actions
        val width = (if filled < actions then actions else filled): natLte(KEY_LEVELS)
    in
        kind_found(
            symbol_at(symbols, first, filled, 0),
            symbol_at(symbols, first, filled, 1),
            symbol_at(symbols, first, filled, 2),
            symbol_at(symbols, first, filled, 3),
            width
        )
    end
end

(* Whether the key has the layout: its list has a symbol or an action, or the key names a kind for it. *)
fn draft_used{g,s:nat | s <= SZ_MAX}(
    map: !KeymapOf(g, s),
    draft: LayoutDraft(s),
    kind: KindRead
):<> bool =
    if draft.actions > 0 then
        true
    else if draft.given andalso (draft.kind >= 0 orelse kind >= 0) then
        true
    else let
        val+ KEYMAP(_, _, symbols, _, _, _, _) = map
    in
        width_filled(symbols, draft.first, draft.width) > 0
    end

(* The layouts of the key: those up to the last it has; k are not ruled out. *)
fun drafts_used{g,s:nat | s <= SZ_MAX}{k:nat | k <= KEY_LAYOUTS} .<k>. (
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    kind: KindRead,
    k: int(k)
):<> natLte(KEY_LAYOUTS) =
    if k > 0 then let
        val draft = drafts[k - 1]
    in
        if draft_used{g,s}(map, draft, kind) then
            k
        else
            drafts_used{g,s}(map, drafts, kind, k - 1)
    end else
        0

(* The layouts k to count of the key go to their places from first on. *)
fun layouts_kept
    {g,s:nat | s <= SZ_MAX; g <= SZ_MAX}
    {f,k,c:nat | f + c <= g; k <= c; c <= KEY_LAYOUTS}
    .<c-k>.
(
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    kind: KindRead,
    first: int(f),
    k: int(k),
    count: int(c)
):<!wrt> void =
    if k < count then let
        val draft = drafts[k]
        val kind_ = draft_kind{g,s}(map, draft, kind)
        val+ KEYMAP(_, layouts, _, _, _, _, _) = map
        val () = layouts[first + k] := @{kind = kind_, first = draft.first, width = draft.width}
    in
        layouts_kept{g,s}(map, drafts, kind, first, k + 1, count)
    end

(* ---- What the symbols of a key are interpreted as ---- *)

fn symbol_told(symbol: KeySymbol):<> SymbolRead = if symbol = NAMELESS then ~1 else symbol

(* The interpretation the virtual modifier of a symbol comes from: ~1 for no symbol, too. *)
fn virtual_source{n:nat | n <= INTERPRETS}(
    interprets: !Interprets,
    count: int(n),
    symbol: KeySymbol,
    place: SymbolPlace,
    mods: ByteValue
):<> [r:int | ~1 <= r; r < n] int(r) =
    if symbol = 0 then
        ~1
    else
        interpret_of(interprets, count, symbol_told(symbol), place, mods)

(* The virtual modifier a symbol's interpretation names stands for the key's real ones. *)
fn symbol_interpreted{m:nat}{n:nat | n <= INTERPRETS}(
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    symbol: KeySymbol,
    place: SymbolPlace,
    mods: ByteValue
):<!wrt> void = let
    val r = virtual_source(interprets, count, symbol, place, mods)
in
    if r >= 0 then let
        val one = interprets[r]
        val counts = (
            case+ place of
            | FirstPlace() => true
            | FirstLevel() => not(one.first_only)
            | OtherPlace() => not(one.first_only)
        ): bool
    in
        if counts then virtual_stands{m}(virtuals, one.virtual, @{real = mods, beyond = false})
    end
end

fun layout_interpreted
    {m:nat}
    {n:nat | n <= INTERPRETS}
    {ls:addr}
    {s,f,w,k:nat | f + w <= s; k <= w; s <= SZ_MAX}
    .<w-k>.
(
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    symbols: !arrayptr(KeySymbol, ls, s),
    first: int(f),
    width: int(w),
    k: int(k),
    layout: natLt(KEY_LAYOUTS),
    mods: ByteValue
):<!wrt> void =
    if k < width then let
        val symbol = symbols[first + k]
        val place = (
            if k > 0 then
                OtherPlace()
            else if layout > 0 then
                FirstLevel()
            else
                FirstPlace()
        ): SymbolPlace
        val () = symbol_interpreted{m}(virtuals, interprets, count, symbol, place, mods)
    in
        layout_interpreted{m}(
            virtuals,
            interprets,
            count,
            symbols,
            first,
            width,
            k + 1,
            layout,
            mods
        )
    end

fn draft_interpreted{m:nat}{n:nat | n <= INTERPRETS}{g,s:nat | s <= SZ_MAX}(
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    map: !KeymapOf(g, s),
    draft: LayoutDraft(s),
    layout: natLt(KEY_LAYOUTS),
    mods: ByteValue
):<!wrt> void =
    if not(draft.acts) then let
        val+ KEYMAP(_, _, symbols, _, _, _, _) = map
    in
        layout_interpreted{m}(
            virtuals,
            interprets,
            count,
            symbols,
            draft.first,
            draft.width,
            0,
            layout,
            mods
        )
    end

(* The symbols of the layouts from k on. A key without real modifiers has none to give a name to. *)
fun key_interpreted
    {m:nat}
    {n:nat | n <= INTERPRETS}
    {g,s:nat | s <= SZ_MAX}
    {k:nat | k <= KEY_LAYOUTS}
    .<KEY_LAYOUTS-k>.
(
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    k: int(k),
    mods: ByteValue
):<!wrt> void =
    if mods = 0 then
        ()
    else if k < LAYOUT_COUNT then let
        val draft = drafts[k]
        val () = draft_interpreted{m}{n}{g,s}(virtuals, interprets, count, map, draft, k, mods)
    in
        key_interpreted{m}{n}{g,s}(virtuals, interprets, count, map, drafts, k + 1, mods)
    end

(* Whether the key goes on typing while it is held: as the map says, else as its first symbol is interpreted, and
   when nothing interprets it, it does. *)
fn key_repeats{n:nat | n <= INTERPRETS}{g,s:nat | s <= SZ_MAX}(
    interprets: !Interprets,
    count: int(n),
    map: !KeymapOf(g, s),
    draft: LayoutDraft(s),
    said: RepeatSaid,
    mods: ByteValue
):<> bool =
    case+ said of
    | RepeatYes() => true
    | RepeatNo() => false
    | RepeatUnsaid() => let
            val+ KEYMAP(_, _, symbols, _, _, _, _) = map
            val symbol = symbol_at(symbols, draft.first, draft.width, 0)
        in
            if symbol = 0 then
                false
            else if draft.acts then
                false
            else let
                val r = interpret_of(interprets, count, symbol_told(symbol), FirstPlace(), mods)
            in
                if r < 0 then
                    true
                else let
                    val one = interprets[r]
                in
                    one.repeats
                end
            end
        end

(* The symbols without a number are none from now on. Whether there is another among them. *)
fun symbols_settled{ls:addr}{s,k,u:nat | k <= u; u <= s; s <= SZ_MAX} .<u-k>. (
    symbols: !arrayptr(KeySymbol, ls, s),
    k: int(k),
    used: int(u),
    some: bool
):<!wrt> bool =
    if k < used then let
        val symbol = symbols[k]
    in
        if symbol = NAMELESS then let
            val () = symbols[k] := 0
        in
            symbols_settled(symbols, k + 1, used, some)
        end else
            symbols_settled(symbols, k + 1, used, (if symbol > 0 then true else some))
    end else
        some

(* ---- The section ---- *)

(* What is used of the room for layouts and symbols, and whether there was room for all. *)
typedef KeysKept(g:int,s:int) = @{
    layouts = natLte(g),
    symbols = natLte(s),
    fits = bool
}

(* The key of that code is what drafts and said tell of it. *)
fn key_kept{m:nat | m <= SZ_MAX}{n:nat | n <= INTERPRETS}{g,s:nat | g <= SZ_MAX; s <= SZ_MAX}(
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    said: KeySaid,
    code: natLt(KEYMAP_KEYS),
    mods: ByteValue,
    kept: &KeysKept(g, s) >> _
):<!wrt> void = let
    val () = key_interpreted{m}{n}{g,s}(
        virtuals,
        interprets,
        count,
        map,
        drafts,
        0,
        (if said.named then 0 else mods)
    )
    val repeats = key_repeats{n}{g,s}(interprets, count, map, drafts[0], said.repeats, mods)
    val layouts = drafts_used{g,s}(map, drafts, said.kind, LAYOUT_COUNT)
    val first = kept.layouts
    val+ KEYMAP(rows, _, _, _, _, room, _) = map
in
    if first + layouts <= room then let
        val () = rows[code] := @{
            first = first,
            count = layouts,
            beyond = said.beyond,
            repeats = repeats
        }
        val () = kept.layouts := first + layouts
    in
        layouts_kept{g,s}(map, drafts, said.kind, first, 0, layouts)
    end else
        kept.fits := false
end

(* key <AE01> { ... }; from after the word key on: the place after its brace. *)
fn key_read
    {g,s:nat | g <= SZ_MAX; s <= SZ_MAX}
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i:nat | i <= e}
    {n:nat | n <= INTERPRETS}
(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m),
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    kinds: !KindNames(m),
    held: !KeyModifiers,
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    kept: &KeysKept(g, s) >> _
):<!wrt> [x:nat | i <= x; x <= e] int(x) = let
    val name = token(text, i, e)
    val open_ = mark_after(text, name.next, e, CHAR_LBRACE)
    val close = mark_after(text, open_.next, e, CHAR_RBRACE)
    val code = key_word_code(names, text, name.kind, name.at, name.size)
in
    if code < 0 then
        close.next
    else let
        val mods = bufn_get(held, code)
        var said: KeySaid = key_begun{s}(drafts)
        var used: natLte(s) = kept.symbols
        val () = statements_read(
            text,
            open_.next,
            close.at,
            virtuals,
            kinds,
            map,
            used,
            drafts,
            mods,
            said
        )
        val () = kept.symbols := used
        val () = if not(said.fits) then kept.fits := false
        val () =
            key_kept{m}{n}{g,s}(virtuals, interprets, count, map, drafts, said, code, mods, kept)
    in
        close.next
    end
end

(* The statement whose first word is at i, and the place after it. *)
fn section_statement
    {g,s:nat | g <= SZ_MAX; s <= SZ_MAX}
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i:nat | i < e}
    {n:nat | n <= INTERPRETS}
(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m),
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    kinds: !KindNames(m),
    held: !KeyModifiers,
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    kept: &KeysKept(g, s) >> _
):<!wrt> [x:nat | i < x; x <= e] int(x) = let
    val word = token(text, i, e)
    val next = token(text, word.next, e)
in
    if word_is(text, word.at, word.size, "key") andalso next.mark <> CHAR_DOT then
        key_read{g,s}(
            text,
            word.next,
            e,
            names,
            virtuals,
            interprets,
            count,
            kinds,
            held,
            map,
            drafts,
            kept
        )
    else if word_is(text, word.at, word.size, "virtual_modifiers") then
        virtual_declared(virtuals, text, word.next, e)
    else let
        val stop = mark_after(text, i, e, CHAR_SEMICOLON)
    in
        stop.next
    end
end

fun keys_from
    {g,s:nat | g <= SZ_MAX; s <= SZ_MAX}
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i:nat | i <= e}
    {n:nat | n <= INTERPRETS}
    .<e-i>.
(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    names: !KeyNames(m),
    virtuals: !VirtualModifiers(m),
    interprets: !Interprets,
    count: int(n),
    kinds: !KindNames(m),
    held: !KeyModifiers,
    map: !KeymapOf(g, s),
    drafts: !KeyDrafts(s),
    kept: &KeysKept(g, s) >> _
):<!wrt> void =
    if i < e then let
        val next = section_statement{g,s}(
            text,
            i,
            e,
            names,
            virtuals,
            interprets,
            count,
            kinds,
            held,
            map,
            drafts,
            kept
        )
    in
        keys_from{g,s}(
            text,
            next,
            e,
            names,
            virtuals,
            interprets,
            count,
            kinds,
            held,
            map,
            drafts,
            kept
        )
    end

implement keymap_keys_read{m}{n}{g,s}(
    text,
    symbols,
    modifiers,
    names,
    virtuals,
    interprets,
    count,
    kinds,
    map
) = let
    val held = bufn_make(KEY_COUNT)
    val () = key_modifiers_clear(held, 0)
    val () = key_modifiers_from(text, modifiers.from, modifiers.upto, names, virtuals, held)
    val drafts = mem_array_make_elt<LayoutDraft(s)>(i2sz(LAYOUT_COUNT), draft_none{s}())
    var kept: KeysKept(g, s) = @{layouts = 0, symbols = 0, fits = true}
    val () = keys_from{g,s}(
        text,
        symbols.from,
        symbols.upto,
        names,
        virtuals,
        interprets,
        count,
        kinds,
        held,
        map,
        drafts,
        kept
    )
    val () = mem_array_free<LayoutDraft(s)>(drafts, i2sz(LAYOUT_COUNT))
    val () = bufn_free(held)
    val+ KEYMAP(_, _, cells, _, _, _, _) = map
    val some = symbols_settled(cells, 0, kept.symbols, false)
in
    if not(kept.fits) then
        KeysTooMany()
    else if some then
        KeysTold()
    else
        KeysNone()
end
