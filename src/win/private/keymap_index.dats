#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "win/private/keymap_text.sats"
staload "win/private/keymap_index.sats"

fn section_none{m:nat}():<> Section(m) = @{from = 0, upto = 0}

implement keymap_index_none{m}() =
    @{
        keycodes = section_none{m}(),
        types = section_none{m}(),
        compat = section_none{m}(),
        symbols = section_none{m}(),
        modifiers = section_none{m}(),
        lists = 0,
        commas = 0
    }

(* ---- One section ---- *)

(* What a walk over a section comes to: whether its closing brace is there, where that is and what follows
   it, and the counts and the place of KeymapIndex. *)
typedef Body(i:int,e:int) = [z,x,f,l,c:nat | i <= z; z <= x; x <= e; f <= z; l <= e; c <= e] @{
    closed = bool,
    upto = int(z),
    next = int(x),
    modifiers = int(f),
    lists = int(l),
    commas = int(c)
}

(* The brackets that are open at i, and the [ and the commas before it. *)
typedef Walked(i:int) = [d,l,c:nat | d <= i; l <= i; c <= i] @{
    depth = int(d),
    lists = int(l),
    commas = int(c)
}

fn shallower{d:nat}(depth: int(d)):<> [r:nat | r <= d] int(r) = if depth > 0 then depth - 1 else 0

(* The same at next, after the word at i: mark is its byte when it is a mark. *)
fn walked_over{i,x:nat | i < x; x <= SZ_MAX}(
    i: int(i),
    w: Walked(i),
    mark: ByteValue,
    next: int(x)
):<> Walked(x) =
    if mark = CHAR_COMMA then
        @{depth = w.depth, lists = w.lists, commas = w.commas + 1}
    else if mark = CHAR_LBRACKET then
        @{depth = w.depth + 1, lists = w.lists + 1, commas = w.commas}
    else if mark = CHAR_LBRACE orelse mark = CHAR_LPAREN then
        @{depth = w.depth + 1, lists = w.lists, commas = w.commas}
    else if mark = CHAR_RBRACKET orelse mark = CHAR_RBRACE orelse mark = CHAR_RPAREN then let
        val depth = shallower(w.depth)
    in
        @{depth = depth, lists = w.lists, commas = w.commas}
    end else
        @{depth = w.depth, lists = w.lists, commas = w.commas}

(* The place found before z, z itself when there was none. *)
fn found_or{z:nat}{f:int | ~1 <= f; f <= z}(f: int(f), z: int(z)):<> [r:nat | r <= z] int(r) =
    if f < 0 then z else f

fn body_end
    {m,e:nat | e <= m; m <= SZ_MAX}
    {i,a,x:nat | i <= a; a <= x; x <= e}
    {f:int | ~1 <= f; f <= i}
(i: int(i), closed: bool, w: Walked(i), f: int(f), at: int(a), next: int(x)):<> Body(i, e) = let
    val modifiers = found_or(f, at)
in
    @{
        closed = closed,
        upto = at,
        next = next,
        modifiers = modifiers,
        lists = w.lists,
        commas = w.commas
    }
end

(* The body from i on. modifiers: where its first modifier_map statement is, ~1 before there is one. *)
fun body_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}{f:int | ~1 <= f; f <= i} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    w: Walked(i),
    modifiers: int(f)
):<> Body(i, e) =
    if i < e then let
        val word = token(text, i, e)
    in
        case+ word.kind of
        | TokenMark() =>
            if word.mark = CHAR_RBRACE andalso w.depth = 0 then
                body_end{m,e}(i, true, w, modifiers, word.at, word.next)
            else
                body_from(text, word.next, e, walked_over(i, w, word.mark, word.next), modifiers)
        | TokenWord() =>
            if modifiers < 0
                andalso w.depth = 0
                andalso word_is(text, word.at, word.size, "modifier_map")
            then
                body_from(text, word.next, e, walked_over(i, w, 0, word.next), word.at)
            else
                body_from(text, word.next, e, walked_over(i, w, 0, word.next), modifiers)
        | TokenKey() => body_from(text, word.next, e, walked_over(i, w, 0, word.next), modifiers)
        | TokenText() => body_from(text, word.next, e, walked_over(i, w, 0, word.next), modifiers)
        | TokenEnd() => body_end{m,e}(i, false, w, modifiers, e, e)
        | TokenBroken() => body_end{m,e}(i, false, w, modifiers, e, e)
    end else
        body_end{m,e}(i, false, w, modifiers, e, e)

(* After the word that names a block: its title, when it has one, and the opening brace. The place after the
   brace, ~1 when there is none. *)
fn opened{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> [j:int | j == ~1 || (i <= j && j <= e)] int(j) = let
    val title = token(text, i, e)
    val after = (
        case+ title.kind of
        | TokenText() => token(text, title.next, e)
        | TokenEnd() => title
        | TokenWord() => title
        | TokenKey() => title
        | TokenMark() => title
        | TokenBroken() => title
    ): Token(i, e)
in
    if after.mark = CHAR_LBRACE then
        after.next
    else
        ~1
end

(* ---- The sections of the map ---- *)

datatype SectionName =
    | SectionKeycodes
    | SectionTypes
    | SectionCompat
    | SectionSymbols
    (* a section the program has no use for *)
    | SectionOther
    (* a word that begins none: default, partial, alphanumeric_keys and the like stand before one *)
    | SectionFlag

fn section_named{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> SectionName =
    if word_is(text, at, size, "xkb_keycodes") then
        SectionKeycodes()
    else if word_is(text, at, size, "xkb_types") then
        SectionTypes()
    else if word_is(text, at, size, "xkb_compatibility") then
        SectionCompat()
    else if word_is(text, at, size, "xkb_compat") then
        SectionCompat()
    else if word_is(text, at, size, "xkb_symbols") then
        SectionSymbols()
    else if word_is(text, at, size, "xkb_geometry") then
        SectionOther()
    else
        SectionFlag()

(* The section is what lies from its start, from, to where its walk ended. *)
fn section_kept{e:nat | e <= SZ_MAX}{i:nat | i <= e}(
    index: &KeymapIndex(e) >> _,
    name: SectionName,
    from: int(i),
    body: Body(i, e)
):<!wrt> void =
    case+ name of
    | SectionKeycodes() => index.keycodes := @{from = from, upto = body.upto}
    | SectionTypes() => index.types := @{from = from, upto = body.upto}
    | SectionCompat() => index.compat := @{from = from, upto = body.upto}
    | SectionSymbols() =>
        (
            index.symbols := @{from = from, upto = body.upto};
            index.modifiers := @{from = body.modifiers, upto = body.upto};
            index.lists := body.lists;
            index.commas := body.commas
        )
    | SectionOther() => ()
    | SectionFlag() => ()

(* One loop of both: a map of any number of sections takes no more of the stack. *)
fnx sections_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    index: &KeymapIndex(e) >> _
):<!wrt> KeymapShape =
    if i < e then let
        val word = token(text, i, e)
    in
        case+ word.kind of
        | TokenWord() => let
                val name = section_named(text, word.at, word.size)
            in
                case+ name of
                | SectionFlag() => sections_from(text, word.next, e, index)
                | SectionKeycodes() => section_from(text, word.next, e, index, name)
                | SectionTypes() => section_from(text, word.next, e, index, name)
                | SectionCompat() => section_from(text, word.next, e, index, name)
                | SectionSymbols() => section_from(text, word.next, e, index, name)
                | SectionOther() => section_from(text, word.next, e, index, name)
            end
        | TokenMark() =>
            if word.mark = CHAR_RBRACE then
                KeymapWhole()
            else if word.mark = CHAR_SEMICOLON then
                sections_from(text, word.next, e, index)
            else
                KeymapBroken()
        | TokenKey() => KeymapBroken()
        | TokenText() => KeymapBroken()
        | TokenEnd() => KeymapBroken()
        | TokenBroken() => KeymapBroken()
    end else
        KeymapBroken()

(* The section whose name ends at i, and those after it. *)
and section_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e),
    index: &KeymapIndex(e) >> _,
    name: SectionName
):<!wrt> KeymapShape = let
    val from = opened(text, i, e)
in
    if from < 0 then
        KeymapBroken()
    else if from > i then let
        val body = body_from(text, from, e, @{depth = 0, lists = 0, commas = 0}, ~1)
    in
        if body.closed then let
            val () = section_kept{e}(index, name, from, body)
        in
            sections_from(text, body.next, e, index)
        end else
            KeymapBroken()
    end else
        KeymapBroken()
end

(* The words before xkb_keymap are flags of it. *)
fun keymap_from{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e} .<e-i>. (
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> [j:int | j == ~1 || (i <= j && j <= e)] int(j) =
    if i < e then let
        val word = token(text, i, e)
    in
        case+ word.kind of
        | TokenWord() =>
            if word_is(text, word.at, word.size, "xkb_keymap") then
                opened(text, word.next, e)
            else
                keymap_from(text, word.next, e)
        | TokenMark() => ~1
        | TokenKey() => ~1
        | TokenText() => ~1
        | TokenEnd() => ~1
        | TokenBroken() => ~1
    end else
        ~1

implement keymap_index(text, n, index) = let
    val from = keymap_from(text, 0, n)
in
    if from < 0 then
        KeymapBroken()
    else
        sections_from(text, from, n, index)
end
