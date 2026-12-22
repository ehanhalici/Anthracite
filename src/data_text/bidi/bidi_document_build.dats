#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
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
fun paragraph_end{c,i:nat | i < c; c <= SZ_MAX} .<c-i>. (
    c: int(c),
    map: !PropertyMap(2),
    text: !ScalarTextOf(c),
    i: int(i)
):<1> [j:int | i < j; j <= c] int(j) = let
    val cp = scalar_value_at(text, i)
    val kind = bidi_class_of(property_value_of(map, cp))
    val following = i + 1
in
    if bidi_is_paragraph_separator(kind) then (
        if following >= c then
            following
        else if cp = 13 andalso scalar_value_at(text, following) = 10 then
            following + 1
        else
            following
    ) else if following < c then
        paragraph_end(c, map, text, following)
    else
        following
end

(* The work covers the scalars start..start+w of a text of k scalars: its position i is the document
   position start + i, before the paragraph's end start + w <= k. *)
fun store_paragraph{k:nat | k <= SZ_MAX}{s,w:nat | s + w <= k}{m,i:nat | i + m <= w} .<m>. (
    m: int(m),
    document: !BidiDocumentOf(k),
    work: !BidiWorkOf(w),
    start: int(s),
    i: int(i),
    finish: int(s + w),
    base: BidiBase
):<!wrt> void =
    if m = 0 then
        ()
    else let
        val () = bidi_document_store_at(document, start + i, bidi_level_at(work, i), base, finish)
    in
        store_paragraph(m - 1, document, work, start, i + 1, finish, base)
    end

(* The end of the paragraph that starts at i, or ~1 when the paragraph was rejected. *)
typedef Built(i:int,c:int) = [j:int | j == ~1 || (i < j && j <= c)] int(j)

fn stored_paragraph{c,i,f:nat | i < f; f <= c; c <= SZ_MAX}(
    document: !BidiDocumentOf(c),
    work: BidiWorkOf(f - i),
    resolution: BidiResolution,
    start: int(i),
    finish: int(f)
):<1> Built(i, c) = let
    val sound = bidi_links_sound(resolution.links)
    val () =
        if sound then
            store_paragraph(bidi_count(work), document, work, start, 0, finish, resolution.base)
        else
            ()
    val () = bidi_dispose(work)
in
    if sound then finish else ~1
end

fn resolved_paragraph{c,i,f:nat | i < f; f <= c; c <= SZ_MAX}(
    document: !BidiDocumentOf(c),
    text: !ScalarTextOf(c),
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    work: BidiExplicitOf(f - i),
    start: int(i),
    finish: int(f)
):<1> Built(i, c) = let
    val resolution = bidi_resolve(work, text, brackets, direction)
in
    stored_paragraph(document, work, resolution, start, finish)
end

fn build_paragraph{c,i:nat | i < c; c <= SZ_MAX}(
    document: !BidiDocumentOf(c),
    map: !PropertyMap(2),
    text: !ScalarTextOf(c),
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    c: int(c),
    start: int(i)
):<1> Built(i, c) = let
    val finish = paragraph_end(c, map, text, start)
in
    resolved_paragraph(
        document,
        text,
        brackets,
        direction,
        bidi_make_span(map, text, start, finish),
        start,
        finish
    )
end

fun build_all{c,i:nat | i <= c; c <= SZ_MAX} .<c-i>. (
    document: !BidiDocumentOf(c),
    map: !PropertyMap(2),
    text: !ScalarTextOf(c),
    brackets: !BidiBrackets,
    direction: ParagraphDirection,
    c: int(c),
    start: int(i)
):<1> bool =
    if start >= c then
        true
    else let
        val finish = build_paragraph(document, map, text, brackets, direction, c, start)
    in
        if finish < 0 then
            false
        else
            build_all(document, map, text, brackets, direction, c, finish)
    end

implement bidi_document_make(map, text, brackets, direction) = let
    val document = bidi_document_blank(scalar_count(text))
    val n = bidi_document_count(document)
in
    if build_all(document, map, text, brackets, direction, n, 0) then
        DocumentBuilt(document)
    else let
        val () = bidi_document_dispose(document)
    in
        DocumentRejected()
    end
end
