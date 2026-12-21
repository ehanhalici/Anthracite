#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "data_text/bidi/bidi_resolution.sats"
staload "data_text/bidi/bidi_document.sats"
#include "data_text/private/buf_slot.hats"

fn base_byte(base: BidiBase):<> BidiBaseByte = if base = 0 then '\000' else '\001'

implement bidi_document_blank{n}(count) =
    BidiDocument(
        alloc(count),
        mem_array_make_elt<BidiBaseByte>(i2sz(count), base_byte(0)),
        mem_array_make_elt<ParagraphEnd(n)>(i2sz(count), 0),
        count
    )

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
    char2int1(arrayptr_get_at_gint<BidiBaseByte>(bases, i))
end

implement bidi_document_paragraph_end_at{n}{i}(document, i) = let
    val+ BidiDocument(levels, bases, ends, n) = document
in
    arrayptr_get_at_gint<ParagraphEnd(n)>(ends, i)
end

implement bidi_document_store_at{n}{i,e}(document, i, level, base, finish) = let
    val+ BidiDocument(levels, bases, ends, n) = document
    val () = bufn_set(levels, i, level)
    val () = arrayptr_set_at_gint<BidiBaseByte>(bases, i, base_byte(base))
in
    arrayptr_set_at_gint<ParagraphEnd(n)>(ends, i, finish)
end

implement bidi_document_dispose(document) = let
    val+ ~BidiDocument(levels, bases, ends, n) = document
    val () = bufn_free(levels)
    val () = mem_array_free(bases, i2sz(n))
in
    mem_array_free(ends, i2sz(n))
end
