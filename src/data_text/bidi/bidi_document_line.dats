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
staload "data_text/bidi/bidi_line.sats"

(* The work covers the document positions start..start+w: its position i takes the paragraph level of
   the document position start + i < k. *)
fun copy_levels{k,s,w:nat | s + w <= k; k <= SZ_MAX}{m,i:nat | i + m <= w} .<m>. (
    m: int(m),
    document: !BidiDocumentOf(k),
    work: !BidiWorkOf(w),
    start: int(s),
    i: int(i)
): void =
    if m = 0 then
        ()
    else let
        val () = bidi_set_level_at(work, i, bidi_document_level_at(document, start + i))
    in
        copy_levels(m - 1, document, work, start, i + 1)
    end

fun ordered_line{k,s,f:nat | s <= f; f <= k; k <= SZ_MAX}(
    document: !BidiDocumentOf(k),
    work: BidiWorkOf(f - s),
    start: int(s)
): BidiLineOrdered = let
    val n = bidi_count(work)
    val () = copy_levels(n, document, work, start, 0)
    val base =
        if n = 0 then
            0
        else
            bidi_document_base_at(document, start)
    val () = bidi_line_reset(work, n, base)
    val order = bidi_line_order_from(work, n, start)
    val () = bidi_dispose(work)
in
    LineOrdered(order)
end

(* A non-empty line lies inside the paragraph that starts at its first scalar. *)
fun in_paragraph{k,s,f:nat | s <= f; f <= k}(
    document: !BidiDocumentOf(k),
    start: int(s),
    finish: int(f)
): bool =
    if start = finish then
        true
    else if start < finish then
        ile(finish, bidi_document_paragraph_end_at(document, start))
    else
        false

fun made_line{k,s,f:nat | s <= f; f <= k; k <= SZ_MAX}(
    document: !BidiDocumentOf(k),
    map: !PropertyMap(2),
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f)
): BidiLineOrdered = ordered_line{k,s,f}(document, bidi_make_span(map, text, start, finish), start)

implement bidi_document_line(document, map, text, start, finish) = let
    val s = airlock_int(start)
    val f = airlock_int(finish)
    val count = bidi_document_count(document)
in
    if s < 0 then
        LineRejected()
    else if f < s then
        LineRejected()
    else if f > count then
        LineRejected()
    else if in_paragraph(document, s, f) then
        made_line(document, map, text, s, f)
    else
        LineRejected()
end
