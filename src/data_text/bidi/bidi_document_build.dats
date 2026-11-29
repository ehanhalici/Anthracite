#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_resolution.sats"
staload "data_text/bidi/bidi_document.sats"
staload "data_text/bidi/bidi_predicates.sats"

(* Paragraph at i < c ends strictly after i: c - i shrinks per scalar. *)
fun paragraph_end{c,i:nat | i < c} .<c-i>. (
    c: int(c),
    map: !PropertyMap(2),
    text: !ScalarTextOf(c),
    i: int(i)
): [j:int | i < j; j <= c] int(j) = let
    val cp = scalar_value_at(text, i)
    val kind = bidi_class_of(property_value(map, cp))
    val following = i + 1
in
    if bidi_is_paragraph_separator(kind) then (
        if following < c then (
            if ieq(cp, 13) andalso ieq(scalar_value_at(text, following), 10) then
                following + 1
            else
                following
        ) else
            following
    ) else if following < c then
        paragraph_end(c, map, text, following)
    else
        following
end

(* The work covers the scalars start..start+w of a text of k scalars: its position i is the document
   position start + i < k. *)
fun store_paragraph{k:nat}{s,w:nat | s + w <= k}{m,i:nat | i + m <= w} .<m>. (
    m: int(m),
    document: !BidiDocumentOf(k),
    work: !BidiWorkOf(w),
    start: int(s),
    i: int(i),
    finish: int,
    base: int
): void =
    if m = 0 then
        ()
    else let
        val () = bidi_document_store_at(document, start + i, bidi_level_at(work, i), base, finish)
    in
        store_paragraph(m - 1, document, work, start, i + 1, finish, base)
    end

typedef Built(i:int,c:int) = [j:int | i < j; j <= c] @{
    ok = bool,
    finish = int(j)
}

fun resolved_paragraph{c,i,f:nat | i < f; f <= c}(
    document: !BidiDocumentOf(c),
    text: !ScalarTextOf(c),
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    work: BidiWorkOf(f - i),
    start: int(i),
    finish: int(f)
): Built(i, c) = let
    val resolution = bidi_resolve(work, text, brackets, direction)
    val () =
        if resolution.ok then
            store_paragraph(bidi_count(work), document, work, start, 0, finish, resolution.base)
        else
            ()
    val () = bidi_dispose(work)
in
    @{ok = resolution.ok, finish = finish}
end

fun build_paragraph{c,i:nat | i < c}(
    document: !BidiDocumentOf(c),
    map: !PropertyMap(2),
    text: !ScalarTextOf(c),
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    c: int(c),
    start: int(i)
): Built(i, c) = let
    val finish = paragraph_end(c, map, text, start)
in
    case+ bidi_make_range(map, text, start, finish) of
    | ~WorkRejected() => @{ok = false, finish = finish}
    | ~WorkMade(work) =>
        resolved_paragraph(document, text, brackets, direction, work, start, finish)
end

fun build_all{c,i:nat | i <= c} .<c-i>. (
    document: !BidiDocumentOf(c),
    map: !PropertyMap(2),
    text: !ScalarTextOf(c),
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    c: int(c),
    start: int(i)
): bool =
    if start >= c then
        true
    else let
        val built = build_paragraph(document, map, text, brackets, direction, c, start)
    in
        if built.ok then
            build_all(document, map, text, brackets, direction, c, built.finish)
        else
            false
    end

implement bidi_document_make(map, text, brackets, direction) = let
    val n = scalar_count(text)
    val document = bidi_document_blank(n)
in
    if build_all(document, map, text, brackets, direction, n, 0) then
        DocumentBuilt(document)
    else let
        val () = bidi_document_dispose(document)
    in
        DocumentRejected()
    end
end
