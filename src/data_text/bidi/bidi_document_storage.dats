#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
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

implement bidi_document_paragraph_end_at(document, i) = let
    val+ BidiDocument(levels, bases, ends, n) = document
in
    checked_upto("bidi_document_paragraph_end_at", bufn_get32(ends, i), n)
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
