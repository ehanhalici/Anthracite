#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/checked_ix.hats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_resolution.sats"
staload "data_text/bidi/bidi_document.sats"
#include "data_text/private/buf_slot.hats"

implement bidi_document_blank{n}(count) =
    BidiDocument(alloc(count), alloc(count), alloc(4 * count), count)

implement bidi_document_count(document) = let
    val+ BidiDocument(levels, bases, ends, n) = document
in
    n
end

implement bidi_document_level_at(document, i) = let
    val+ BidiDocument(levels, bases, ends, n) = document
in
    bufn_get(levels, i)
end

implement bidi_document_base_at(document, i) = let
    val+ BidiDocument(levels, bases, ends, n) = document
in
    bufn_get(bases, i)
end

(* A stored paragraph end is a word of a word buffer, so its range is not in its type: read against
   0 <= end <= n, a word outside it is logged under the reader's name and read as the near end. *)
fn paragraph_end{n:nat}(word: I32, n: int(n)):<1> [r:nat | r <= n] int(r) =
    if word < 0 then let
        val () = int_range_rejected("bidi_document_paragraph_end_at", word)
    in
        0
    end else if word <= n then
        word
    else let
        val () = int_range_rejected("bidi_document_paragraph_end_at", word)
    in
        n
    end

implement bidi_document_paragraph_end_at(document, i) = let
    val+ BidiDocument(levels, bases, ends, n) = document
in
    paragraph_end(bufn_get32(ends, i), n)
end

implement bidi_document_store_at(document, i, level, base, finish) = let
    val+ BidiDocument(levels, bases, ends, n) = document
    val () = bufn_set(levels, i, level)
    val () = bufn_set(bases, i, base)
in
    bufn_set32(ends, i, finish)
end

implement bidi_document_dispose(document) = let
    val+ ~BidiDocument(levels, bases, ends, n) = document
    val () = bufn_free(levels)
    val () = bufn_free(bases)
in
    bufn_free(ends)
end
